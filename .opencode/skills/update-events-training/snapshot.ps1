param(
    [string]$KioskPath = "index.html",
    [switch]$VerifyUrls,
    [switch]$RenderPreviews
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Normalize-Url {
    param([string]$Value)
    if (-not $Value) { return "" }
    return $Value.Trim().TrimEnd("/").ToLowerInvariant()
}

function Normalize-Title {
    param([string]$Value)
    if (-not $Value) { return "" }
    $text = [System.Net.WebUtility]::HtmlDecode($Value)
    $text = $text.Replace([char]0x2013, "-").Replace([char]0x2014, "-")
    $text = [regex]::Replace($text, "\s+", " ")
    return $text.Trim().ToLowerInvariant()
}

function Get-QuotedValue {
    param([string]$Block, [string]$Key)
    $values = @()
    foreach ($match in [regex]::Matches($Block, "\b${Key}:\s*")) {
        $index = $match.Index + $match.Length
        if ($index -ge $Block.Length) { continue }
        $quote = $Block[$index]
        if ($quote -ne "'" -and $quote -ne '"' -and $quote -ne [char]0x60) { continue }
        $end = $index + 1
        while ($end -lt $Block.Length -and $Block[$end] -ne $quote) { $end++ }
        if ($end -lt $Block.Length) { $values += $Block.Substring($index + 1, $end - $index - 1) }
    }
    return $values
}

function Get-CategoryValues {
    param([string]$Block)
    $values = @()
    $arrayMatch = [regex]::Match($Block, "\bcategory:\s*\[([^\]]*)\]")
    if ($arrayMatch.Success) {
        $sq = [char]39
        $pattern = "$sq([^$sq]+)$sq"
        foreach ($match in [regex]::Matches($arrayMatch.Groups[1].Value, $pattern)) {
            $values += $match.Groups[1].Value
        }
        return $values
    }
    foreach ($value in @(Get-QuotedValue $Block "category")) { $values += $value }
    return $values
}

function Get-ArrayBlock {
    param([string]$Text, [string]$Name)
    $marker = "const $Name = ["
    $start = $Text.IndexOf($marker)
    if ($start -lt 0) { return "" }
    $open = $Text.IndexOf("[", $start)
    if ($open -lt 0) { return "" }
    $depth = 0
    for ($i = $open; $i -lt $Text.Length; $i++) {
        if ($Text[$i] -eq "[") { $depth++ }
        elseif ($Text[$i] -eq "]") {
            $depth--
            if ($depth -eq 0) { return $Text.Substring($open, $i - $open + 1) }
        }
    }
    return ""
}

function Get-ObjectBlocks {
    param([string]$Block)
    $objects = @()
    $depth = 0
    $start = -1
    for ($i = 0; $i -lt $Block.Length; $i++) {
        if ($Block[$i] -eq "{") {
            if ($depth -eq 0) { $start = $i }
            $depth++
        }
        elseif ($Block[$i] -eq "}") {
            $depth--
            if ($depth -eq 0 -and $start -ge 0) {
                $objects += $Block.Substring($start, $i - $start + 1)
                $start = -1
            }
        }
    }
    return $objects
}

function Get-KioskItems {
    param([string]$Text, [string]$Name)
    $block = Get-ArrayBlock $Text $Name
    $items = @()
    foreach ($object in Get-ObjectBlocks $block) {
        $urls = @(Get-QuotedValue $object "url")
        $urlFrs = @(Get-QuotedValue $object "urlFr")
        $titles = @(Get-QuotedValue $object "title")
        $titleFrs = @(Get-QuotedValue $object "titleFr")
        if ($urls.Count -eq 0) { continue }
        $urlFrRaw = ""
        $title = ""
        $titleFr = ""
        if ($urlFrs.Count -gt 0) { $urlFrRaw = $urlFrs[0] }
        if ($titles.Count -gt 0) { $title = $titles[0] }
        if ($titleFrs.Count -gt 0) { $titleFr = $titleFrs[0] }
        $year = ""
        $day = ""
        $month = ""
        $years = @(Get-QuotedValue $object "year")
        $days = @(Get-QuotedValue $object "day")
        $months = @(Get-QuotedValue $object "month")
        if ($years.Count -gt 0) { $year = $years[0] }
        if ($days.Count -gt 0) { $day = $days[0] }
        if ($months.Count -gt 0) { $month = $months[0] }
        $items += [pscustomobject]@{
            Url = Normalize-Url $urls[0]
            UrlRaw = $urls[0]
            UrlFr = Normalize-Url $urlFrRaw
            UrlFrRaw = $urlFrRaw
            Title = $title
            TitleFr = $titleFr
            Categories = @(Get-CategoryValues $object)
            Year = $year
            Day = $day
            Month = $month
        }
    }
    return $items
}

function Fetch-Text {
    param([string]$Url)
    try {
        $response = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 30 -Headers @{"User-Agent"="Mozilla/5.0"}
        return [pscustomobject]@{ Ok = $true; Text = $response.Content; Error = "" }
    }
    catch {
        return [pscustomobject]@{ Ok = $false; Text = ""; Error = $_.Exception.Message }
    }
}

function Find-Browser {
    $candidates = @(
        (Join-Path $env:ProgramFiles "Google\Chrome\Application\chrome.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Google\Chrome\Application\chrome.exe"),
        (Join-Path $env:ProgramFiles "Microsoft\Edge\Application\msedge.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Microsoft\Edge\Application\msedge.exe")
    )
    foreach ($path in $candidates) {
        if ($path -and (Test-Path -LiteralPath $path)) { return $path }
    }
    return ""
}

function Get-RenderedHtml {
    param([string]$Url, [string]$BrowserPath)
    if (-not $BrowserPath) { return "" }
    $previous = [Console]::OutputEncoding
    $profile = Join-Path $env:TEMP ("kiosk-alm-" + [guid]::NewGuid().ToString("N"))
    try {
        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
        $html = & $BrowserPath --headless=new --disable-gpu "--user-data-dir=$profile" --virtual-time-budget=15000 --dump-dom $Url 2>$null | Out-String
        return $html
    }
    catch {
        return ""
    }
    finally {
        [Console]::OutputEncoding = $previous
        Remove-Item -LiteralPath $profile -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Test-Url {
    param([string]$Url)
    try {
        $response = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 30 -Headers @{"User-Agent"="Mozilla/5.0"}
        return ("200 " + $Url)
    }
    catch {
        $status = "ERR"
        if ($_.Exception.Response) {
            try { $status = [int]$_.Exception.Response.StatusCode } catch { $status = "ERR" }
        }
        return ($status + " " + $Url + " - " + $_.Exception.Message)
    }
}

function Title-From-Url {
    param([string]$Url)
    $segment = ($Url -split "/") | Where-Object { $_ } | Select-Object -Last 1
    $segment = $segment -replace "-", " "
    $segment = [System.Net.WebUtility]::HtmlDecode($segment)
    $segment = [regex]::Replace($segment, "\s+", " ")
    return (Get-Culture).TextInfo.ToTitleCase($segment.ToLowerInvariant())
}

function Get-LinkMap {
    param([string]$Html, [string]$Kind)
    $map = @{}
    $pattern = '<a\s[^>]*href\s*=\s*["'']([^"'']+)["''][^>]*>(.*?)</a>'
    $options = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
    foreach ($match in [regex]::Matches($Html, $pattern, $options)) {
        $href = $match.Groups[1].Value
        if ($href -match "^https?://") { $absolute = $href }
        elseif ($href.StartsWith("/")) { $absolute = "https://atlasveterans.ca$href" }
        else { continue }
        $normalized = Normalize-Url $absolute
        if ($Kind -eq "training") {
            if ($normalized -notmatch "atlasveterans\.ca/(community/training|fr/communaute/formation)/[^/]+") { continue }
        }
        else {
            if ($normalized -notmatch "atlasveterans\.ca/(community/events|fr/communaute/evenements)/[^/]+") { continue }
        }
         if ($normalized -match "/(live-training|self-paced-training|learn-through-connection)$") { continue }
        $label = [regex]::Replace($match.Groups[2].Value, "<[^>]+>", " ")
        $label = [System.Net.WebUtility]::HtmlDecode($label)
        $label = [regex]::Replace($label, "\s+", " ").Trim()
        if ($label -match "^(more info|more information|learn more|see details|details|view details|register|sign up|voir les d.*tails|plus d'information|en savoir plus|s'inscrire|inscription)\.?$") {
            $label = Title-From-Url $normalized
        }
        if (-not $label) { $label = Title-From-Url $normalized }
        if (-not $map.ContainsKey($normalized)) { $map[$normalized] = $label }
    }
    return $map
}

function Get-SitemapUrls {
    param([string]$Xml)
    $urls = @{}
    foreach ($match in [regex]::Matches($Xml, "<loc>\s*([^<]+)\s*</loc>")) {
        $normalized = Normalize-Url $match.Groups[1].Value
        if ($normalized) { $urls[$normalized] = $true }
    }
    return $urls
}

function Test-KioskPresent {
    param([string]$Url, [string]$Label, [hashtable]$Urls, [hashtable]$Titles)
    if ($Urls.ContainsKey((Normalize-Url $Url))) { return $true }
    $titleKey = Normalize-Title $Label
    if ($titleKey -and $Titles.ContainsKey($titleKey)) { return $true }
    return $false
}

function Strip-Html {
    param([string]$Value)
    if (-not $Value) { return "" }
    $text = [regex]::Replace($Value, "<[^>]+>", " ")
    $text = [System.Net.WebUtility]::HtmlDecode($text)
    return [regex]::Replace($text, "\s+", " ").Trim()
}

function Get-HtmlGroup {
    param([string]$Html, [string]$Pattern)
    $options = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
    $match = [regex]::Match($Html, $Pattern, $options)
    if (-not $match.Success) { return "" }
    return Strip-Html $match.Groups[1].Value
}

function Get-RawGroup {
    param([string]$Html, [string]$Pattern)
    $options = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
    $match = [regex]::Match($Html, $Pattern, $options)
    if (-not $match.Success) { return "" }
    return $match.Groups[1].Value
}

function Get-AttrValue {
    param([string]$Html, [string]$Pattern)
    $match = [regex]::Match($Html, $Pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if (-not $match.Success) { return "" }
    return [System.Net.WebUtility]::HtmlDecode($match.Groups[1].Value).Trim()
}

function Get-CanonicalUrl {
    param([string]$Html)
    $url = Get-AttrValue $Html '<link\b[^>]*rel="canonical"[^>]*href="([^"]+)"'
    if (-not $url) { $url = Get-AttrValue $Html '<link\b[^>]*href="([^"]+)"[^>]*rel="canonical"' }
    return $url
}

function Get-FrenchUrl {
    param([string]$Html)
    $url = Get-AttrValue $Html '<link\b[^>]*rel="alternate"[^>]*hreflang="fr"[^>]*href="([^"]+)"'
    if (-not $url) { $url = Get-AttrValue $Html '<link\b[^>]*href="([^"]+)"[^>]*hreflang="fr"[^>]*rel="alternate"' }
    if (-not $url) { $url = Get-AttrValue $Html '<a\b[^>]*hreflang="fr"[^>]*href="([^"]+)"' }
    if (-not $url) { $url = Get-AttrValue $Html '<a\b[^>]*href="([^"]+)"[^>]*hreflang="fr"' }
    return $url
}

function Get-MetaItems {
    param([string]$Html)
    $options = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
    $items = @()
    foreach ($match in [regex]::Matches($Html, '<div class="iconListItem__content">(.*?)</div>', $options)) {
        $items += Strip-Html $match.Groups[1].Value
    }
    return $items
}

function Get-DetailDateText {
    param([string]$Html, [string[]]$MetaItems)
    $text = Get-HtmlGroup $Html '<strong>Date:</strong>\s*(.*?)(?:<br\s*/?>|</p>)'
    if (-not $text) {
        $dated = @($MetaItems | Where-Object { $_ -match '\d{4}' })
        if ($dated.Count -gt 0) { $text = $dated[0] }
    }
    return $text
}

function Get-DetailEndDate {
    param([string]$Text)
    if (-not $Text) { return $null }
    $months = "(?:January|February|March|April|May|June|July|August|September|October|November|December)"
    $full = @([regex]::Matches($Text, "$months\s+\d{1,2},?\s+\d{4}", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) | ForEach-Object { $_.Value })
    if ($full.Count -eq 0) {
        $short = [regex]::Match($Text, "($months)\s+\d{1,2}\s*-\s*(\d{1,2}),?\s+(\d{4})", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if ($short.Success) {
            $full = @($short.Groups[1].Value + " " + $short.Groups[2].Value + ", " + $short.Groups[3].Value)
        }
    }
    if ($full.Count -eq 0) { return $null }
    $last = $full[-1].Replace(",", "")
    try {
        return [datetime]::Parse($last, [System.Globalization.CultureInfo]::InvariantCulture)
    }
    catch {
        return $null
    }
}

function Get-TypeFromTitle {
    param([string]$Title)
    if ($Title -match 'community|communaut') { return "Community of practice" }
    if ($Title -match 'consultation') { return "Group consultation" }
    if ($Title -match 'workshop|atelier|mastering') { return "Workshop" }
    if ($Title -match 'course|introduction|practice-based|texp|pext') { return "Course" }
    return ""
}

function Get-ModeFromMeta {
    param([string[]]$MetaItems)
    $joined = $MetaItems -join " | "
    if ($joined -match 'Online|virtuel|virtual|Zoom') { return "Online" }
    if ($joined -match 'In person|sur place|Hybrid|hybride') { return "In person or hybrid" }
    return ""
}

function Get-AudienceFromText {
    param([string[]]$MetaItems, [string]$Text)
    $forMeta = @($MetaItems | Where-Object { $_ -match '^(For |Pour )' } | Select-Object -First 1)
    if ($forMeta.Count -gt 0) { return $forMeta[0] }
    if ($Text -match 'service providers|fournisseurs de services') { return "For service providers" }
    if ($Text -match 'Veteran Families|Veterans and Families|v.t.rans') { return "For Veterans and Families" }
    return ""
}

function Convert-OverviewHtml {
    param([string]$Html)
    if (-not $Html) { return "" }
    $text = $Html
    $text = [regex]::Replace($text, '(?i)<br\s*/?>', "`n")
    $text = [regex]::Replace($text, '(?i)</p\s*>', "`n")
    $text = [regex]::Replace($text, '(?i)<li[^>]*>', "- ")
    $text = [regex]::Replace($text, '(?i)</li\s*>', "`n")
    $text = [regex]::Replace($text, '(?i)<[^>]+>', '')
    $text = [System.Net.WebUtility]::HtmlDecode($text)
    $text = [regex]::Replace($text, '[ \t]+', ' ')
    $text = [regex]::Replace($text, '(\r?\n\s*){2,}', "`n")
    return $text.Trim()
}

function Get-CardPreviews {
    param([string]$Html, [string]$Kind)
    $previews = @{}
    if (-not $Html) { return $previews }
    $class = "workshops"
    $path = "(community/training|fr/communaute/formation)"
    if ($Kind -eq "events") {
        $class = "events"
        $path = "(community/events|fr/communaute/evenements)"
    }
    $splitter = '(?is)<div class="contentBlock contentBlock--' + $class + '"'
    $parts = [regex]::Split($Html, $splitter)
    for ($i = 1; $i -lt $parts.Length; $i++) {
        $block = $parts[$i]
        $url = Get-AttrValue $block ('href="([^"]*' + $path + '/[^"]+)"')
        if (-not $url) { continue }
        $previewHtml = Get-RawGroup $block '<div class="p--small element--fullWidthText"[^>]*>(.*?)</div>'
        $preview = Convert-OverviewHtml $previewHtml
        if ($preview) { $previews[(Normalize-Url $url)] = $preview }
    }
    return $previews
}

function Get-SectionFromHtml {
    param([string]$Html, [string]$Id)
    $pattern = '(?is)<h2[^>]*id="' + [regex]::Escape($Id) + '"[^>]*>.*?</h2>(.*?)</div>\s*</div>'
    $match = [regex]::Match($Html, $pattern)
    if (-not $match.Success) { return "" }
    return Convert-OverviewHtml $match.Groups[1].Value
}

function Get-FirstTextColumn {
    param([string]$Html)
    $match = [regex]::Match($Html, '(?is)<div class="wpb_text_column[^"]*"[^>]*>\s*<div class="wpb_wrapper">(.*?)</div>\s*</div>')
    if (-not $match.Success) { return "" }
    return Convert-OverviewHtml $match.Groups[1].Value
}

function Get-SummaryFromHtml {
    param([string]$Html)
    $summary = Get-SectionFromHtml $Html "overview"
    if (-not $summary) { $summary = Get-SectionFromHtml $Html "about" }
    if (-not $summary) { $summary = Get-FirstTextColumn $Html }
    return $summary
}

function Get-AboutFromHtml {
    param([string]$Html)
    if (-not (Get-SectionFromHtml $Html "overview")) { return "" }
    return Get-SectionFromHtml $Html "about"
}

function Get-DetailRecord {
    param([string]$Url, [string]$Preview = "", [string]$FrenchPreview = "")
    $result = Fetch-Text $Url
    if (-not $result.Ok) {
        return [pscustomobject]@{ FetchError = ($Url + " - " + $result.Error) }
    }
    $html = $result.Text
    $title = Get-HtmlGroup $Html '<h1[^>]*class="[^"]*pageTitle[^"]*"[^>]*>(.*?)</h1>'
    if (-not $title) { $title = Title-From-Url $Url }
    $canonical = Get-CanonicalUrl $Html
    if (-not $canonical) { $canonical = $Url }
    $frenchUrl = Get-FrenchUrl $Html
    $metaItems = @(Get-MetaItems $Html)
    $dateText = Get-DetailDateText $Html $MetaItems
    $endDate = Get-DetailEndDate $DateText
    $endLabel = ""
    $endFlag = "NO_DATE"
    if ($endDate) {
        $endLabel = $endDate.ToString("yyyy-MM-dd")
        if ($endDate -lt (Get-Date).Date) { $endFlag = "EXPIRED" }
        else { $endFlag = "ACTIVE" }
    }
    elseif ($DateText -match 'ongoing|continu|self-paced|rythme libre') {
        $endFlag = "ONGOING"
    }
    $overview = Get-HtmlGroup $Html 'Overview</h2>\s*<p>(.*?)</p>'
    $type = Get-TypeFromTitle $Title
    $mode = Get-ModeFromMeta $MetaItems
    $audience = Get-AudienceFromText $MetaItems (($MetaItems -join " ") + " " + $overview)
    $summary = Get-SummaryFromHtml $Html
    $about = Get-AboutFromHtml $Html
    $frTitle = ""
    $frDate = ""
    $frMeta = ""
    $frSummary = ""
    $frAbout = ""
    $frError = ""
    if ($frenchUrl) {
        $frResult = Fetch-Text $frenchUrl
        if ($frResult.Ok) {
            $frTitle = Get-HtmlGroup $frResult.Text '<h1[^>]*class="[^"]*pageTitle[^"]*"[^>]*>(.*?)</h1>'
            $frMetaItems = @(Get-MetaItems $frResult.Text)
            $frDate = Get-DetailDateText $frResult.Text $frMetaItems
            $frMeta = $frMetaItems -join " | "
            $frSummary = Get-SummaryFromHtml $frResult.Text
            $frAbout = Get-AboutFromHtml $frResult.Text
        }
        else {
            $frError = ($frenchUrl + " - " + $frResult.Error)
        }
    }
    return [pscustomobject]@{
        FetchError = ""
        FrenchFetchError = $frError
        Title = $title
        Canonical = $canonical
        FrenchUrl = $frenchUrl
        DateText = $dateText
        EndLabel = $endLabel
        EndFlag = $endFlag
        Type = $type
        Mode = $mode
        Audience = $audience
        Preview = $Preview
        FrenchPreview = $FrenchPreview
        Summary = $summary
        About = $about
        Meta = ($MetaItems -join " | ")
        FrenchTitle = $frTitle
        FrenchDate = $frDate
        FrenchMeta = $frMeta
        FrenchSummary = $frSummary
        FrenchAbout = $frAbout
    }
}

function Format-DetailRecord {
    param([object]$Record)
    $lines = @()
    $lines += "- " + $Record.Title
    $lines += "  URL: " + $Record.Canonical
    $lines += "  FR_URL: " + $(if ($Record.FrenchUrl) { $Record.FrenchUrl } else { "(not found)" })
    $lines += "  DATE: " + $(if ($Record.DateText) { $Record.DateText } else { "(none shown)" })
    $lines += "  ENDS: " + $(if ($Record.EndLabel) { $Record.EndLabel + " [" + $Record.EndFlag + "]" } else { $Record.EndFlag })
    $lines += "  TYPE: " + $(if ($Record.Type) { $Record.Type } else { "(unclear)" }) + " | MODE: " + $(if ($Record.Mode) { $Record.Mode } else { "(unclear)" }) + " | AUDIENCE: " + $(if ($Record.Audience) { $Record.Audience } else { "(unclear)" })
    $lines += "  CARD_PREVIEW: " + $(if ($Record.Preview) { $Record.Preview } else { "(not found - copy the blurb shown on the listing card)" })
    $lines += "  FR_CARD_PREVIEW: " + $(if ($Record.FrenchPreview) { $Record.FrenchPreview } else { "(not found - copy the blurb shown on the listing card)" })
    $lines += "  DETAIL_SUMMARY: " + $(if ($Record.Summary) { $Record.Summary } else { "(no overview found)" })
    if ($Record.About) { $lines += "  DETAIL_ABOUT: " + $Record.About }
    $lines += "  FR_TITLE: " + $(if ($Record.FrenchTitle) { $Record.FrenchTitle } else { "(not found)" })
    $lines += "  FR_DATE: " + $(if ($Record.FrenchDate) { $Record.FrenchDate } else { "(none shown)" })
    $lines += "  FR_META: " + $(if ($Record.FrenchMeta) { $Record.FrenchMeta } else { "(not found)" })
    $lines += "  FR_DETAIL_SUMMARY: " + $(if ($Record.FrenchSummary) { $Record.FrenchSummary } else { "(no overview found)" })
    if ($Record.FrenchAbout) { $lines += "  FR_DETAIL_ABOUT: " + $Record.FrenchAbout }
    return $lines
}

function Normalize-Month {
    param([string]$Value)
    if (-not $Value) { return "" }
    $ascii = [regex]::Replace($Value, "[^\x00-\x7F]", "")
    $parts = $ascii -split '\s*[/-]\s*'
    return $parts[-1].Trim().ToUpperInvariant()
}

function Get-MonthNumber {
    param([string]$Value)
    $map = @{
        "JAN" = 1; "FEV" = 2; "FV" = 2; "FEB" = 2; "MAR" = 3; "AVR" = 4;
        "APR" = 4; "MAI" = 5; "MAY" = 5; "JUN" = 6; "JUL" = 7; "AO" = 8;
        "AOU" = 8; "AUG" = 8; "SEP" = 9; "OCT" = 10; "NOV" = 11; "DEC" = 12;
        "DC" = 12
    }
    if ($map.ContainsKey($Value)) { return $map[$Value] }
    return 0
}

function Get-KioskEndDate {
    param([object]$Item)
    $yearText = [string]$Item.Year
    $yearText = $yearText.Replace([char]0x2013, "-").Replace([char]0x2014, "-")
    $endYear = 0
    $range = [regex]::Match($yearText, "(\d{4})\s*-\s*(\d{2})")
    if ($range.Success) {
        $endYear = 2000 + [int]$range.Groups[2].Value
    }
    else {
        $years = @([regex]::Matches($yearText, "\d{4}") | ForEach-Object { [int]$_.Value })
        if ($years.Count -gt 0) { $endYear = $years[-1] }
    }
    $monthNumber = Get-MonthNumber (Normalize-Month $Item.Month)
    $dayText = [string]$Item.Day
    $dayText = $dayText.Replace([char]0x2013, "-").Replace([char]0x2014, "-")
    $days = @([regex]::Matches($dayText, "\d+") | ForEach-Object { [int]$_.Value })
    if (-not $endYear -or -not $monthNumber -or $days.Count -eq 0) { return $null }
    try {
        return [datetime]::new($endYear, $monthNumber, $days[-1])
    }
    catch {
        return $null
    }
}

function Get-ReviewClass {
    param([object]$Item)
    $categories = @($Item.Categories | ForEach-Object { ([string]$_).ToLowerInvariant() })
    $month = Normalize-Month $Item.Month
    if (@($categories | Where-Object { $_ -eq "self" }).Count -gt 0) { return "KEEP (self-paced)" }
    if ($month -match "ONGOING|CONTINU" -or -not $Item.Year) { return "KEEP (ongoing)" }
    if ([string]$Item.Title -match "community of practice|communaut. de pratique") { return "KEEP (community of practice)" }
    if (@($categories | Where-Object { $_ -eq "connect" }).Count -gt 0) { return "KEEP (connection)" }
    $endDate = Get-KioskEndDate $Item
    if ($endDate) {
        if ($endDate -lt (Get-Date).Date) { return "REVIEW (expired " + $endDate.ToString("yyyy-MM-dd") + ")" }
        return "REVIEW (ends " + $endDate.ToString("yyyy-MM-dd") + ")"
    }
    return "REVIEW (date not parsed)"
}

function Write-Bucket {
    param([string]$Heading, [string[]]$Items)
    Write-Output "## $Heading"
    if ($Items.Count -eq 0) {
        Write-Output "- None"
        Write-Output ""
        return
    }
    foreach ($item in $Items) { Write-Output $item }
    Write-Output ""
}

if (-not (Test-Path -LiteralPath $KioskPath)) { throw "Kiosk file not found: $KioskPath" }

$text = Get-Content -LiteralPath $KioskPath -Raw -Encoding UTF8
$kioskTraining = @(Get-KioskItems $text "TRAINING_DATA")
$kioskEvents = @(Get-KioskItems $text "EVENTS_DATA")

$currentTraining = @{}
$currentEvents = @{}
$knownTraining = @{}
$knownEvents = @{}
$previewTraining = @{}
$previewTrainingFr = @{}
$previewEvents = @{}
$previewEventsFr = @{}
$failures = @()

$browser = ""
if ($RenderPreviews) { $browser = Find-Browser }

$trainingPages = @(
    "https://atlasveterans.ca/community/training/",
    "https://atlasveterans.ca/?training_type=live-training",
    "https://atlasveterans.ca/?training_type=self-paced-training",
    "https://atlasveterans.ca/?training_type=learn-through-connection",
    "https://atlasveterans.ca/fr/communaute/formation/"
)
foreach ($page in $trainingPages) {
    $result = Fetch-Text $page
    if (-not $result.Ok) {
        $failures += "$page - $($result.Error)"
        continue
    }
    $html = $result.Text
    $isFr = $page -match "/fr/"
    $isListing = $page -match "/(community/training|fr/communaute/formation)/$"
    $cards = Get-CardPreviews $html "training"
    if ($cards.Count -eq 0 -and $browser -and $isListing) {
        $rendered = Get-RenderedHtml $page $browser
        if ($rendered) {
            $html = $rendered
            $cards = Get-CardPreviews $rendered "training"
        }
    }
    $links = Get-LinkMap $html "training"
    foreach ($key in $links.Keys) { $currentTraining[$key] = $links[$key] }
    foreach ($key in $cards.Keys) {
        if ($isFr) { $previewTrainingFr[$key] = $cards[$key] }
        else { $previewTraining[$key] = $cards[$key] }
    }
}

$eventPages = @(
    "https://atlasveterans.ca/community/events/",
    "https://atlasveterans.ca/fr/communaute/evenements/"
)
foreach ($page in $eventPages) {
    $result = Fetch-Text $page
    if (-not $result.Ok) {
        $failures += "$page - $($result.Error)"
        continue
    }
    $html = $result.Text
    $isFr = $page -match "/fr/"
    $cards = Get-CardPreviews $html "events"
    $links = Get-LinkMap $html "events"
    foreach ($key in $links.Keys) { $currentEvents[$key] = $links[$key] }
    foreach ($key in $cards.Keys) {
        if ($isFr) { $previewEventsFr[$key] = $cards[$key] }
        else { $previewEvents[$key] = $cards[$key] }
    }
}

$sitemaps = @(
    @{ Url = "https://atlasveterans.ca/workshop-sitemap.xml"; Target = $knownTraining },
    @{ Url = "https://atlasveterans.ca/event-sitemap.xml"; Target = $knownEvents }
)
foreach ($sitemap in $sitemaps) {
    $result = Fetch-Text $sitemap.Url
    if (-not $result.Ok) {
        $failures += "$($sitemap.Url) - $($result.Error)"
        continue
    }
    $urls = Get-SitemapUrls $result.Text
    foreach ($key in $urls.Keys) { $sitemap.Target[$key] = $true }
}
foreach ($key in $currentTraining.Keys) { $knownTraining[$key] = $true }
foreach ($key in $currentEvents.Keys) { $knownEvents[$key] = $true }

$kioskTrainingUrls = @{}
$kioskTrainingTitles = @{}
foreach ($item in $kioskTraining) {
    $kioskTrainingUrls[$item.Url] = $true
    if ($item.UrlFr) { $kioskTrainingUrls[$item.UrlFr] = $true }
    $titleKey = Normalize-Title $item.Title
    $titleFrKey = Normalize-Title $item.TitleFr
    if ($titleKey) { $kioskTrainingTitles[$titleKey] = $true }
    if ($titleFrKey) { $kioskTrainingTitles[$titleFrKey] = $true }
}

$kioskEventUrls = @{}
$kioskEventTitles = @{}
foreach ($item in $kioskEvents) {
    $kioskEventUrls[$item.Url] = $true
    if ($item.UrlFr) { $kioskEventUrls[$item.UrlFr] = $true }
    $titleKey = Normalize-Title $item.Title
    $titleFrKey = Normalize-Title $item.TitleFr
    if ($titleKey) { $kioskEventTitles[$titleKey] = $true }
    if ($titleFrKey) { $kioskEventTitles[$titleFrKey] = $true }
}

$sourceTrainingTitles = @{}
foreach ($key in $currentTraining.Keys) {
    $titleKey = Normalize-Title $currentTraining[$key]
    if ($titleKey) { $sourceTrainingTitles[$titleKey] = $true }
}
$sourceEventTitles = @{}
foreach ($key in $currentEvents.Keys) {
    $titleKey = Normalize-Title $currentEvents[$key]
    if ($titleKey) { $sourceEventTitles[$titleKey] = $true }
}

$missingTraining = @()
$missingTrainingDetails = @()
foreach ($key in @($currentTraining.Keys | Sort-Object)) {
    if (Test-KioskPresent $key $currentTraining[$key] $kioskTrainingUrls $kioskTrainingTitles) {
        continue
    }
    $missingTraining += "- $($currentTraining[$key]) - $key"
    $preview = ""
    if ($previewTraining.ContainsKey($key)) { $preview = $previewTraining[$key] }
    $record = Get-DetailRecord $key $preview
    if ($record.FetchError) {
        $failures += "Detail: $($record.FetchError)"
        continue
    }
    if ($record.FrenchUrl) {
        $frKey = Normalize-Url $record.FrenchUrl
        if ($previewTrainingFr.ContainsKey($frKey)) { $record.FrenchPreview = $previewTrainingFr[$frKey] }
    }
    if ($record.FrenchFetchError) {
        $failures += "French detail: $($record.FrenchFetchError)"
    }
    $missingTrainingDetails += @(Format-DetailRecord $record)
}

$missingEvents = @()
$missingEventDetails = @()
foreach ($key in @($currentEvents.Keys | Sort-Object)) {
    if (Test-KioskPresent $key $currentEvents[$key] $kioskEventUrls $kioskEventTitles) {
        continue
    }
    $missingEvents += "- $($currentEvents[$key]) - $key"
    $preview = ""
    if ($previewEvents.ContainsKey($key)) { $preview = $previewEvents[$key] }
    $record = Get-DetailRecord $key $preview
    if ($record.FetchError) {
        $failures += "Detail: $($record.FetchError)"
        continue
    }
    if ($record.FrenchUrl) {
        $frKey = Normalize-Url $record.FrenchUrl
        if ($previewEventsFr.ContainsKey($frKey)) { $record.FrenchPreview = $previewEventsFr[$frKey] }
    }
    if ($record.FrenchFetchError) {
        $failures += "French detail: $($record.FrenchFetchError)"
    }
    $missingEventDetails += @(Format-DetailRecord $record)
}

$reviewTraining = @()
$urlMismatchTraining = @()
foreach ($item in $kioskTraining) {
    if ($currentTraining.ContainsKey($item.Url) -or $currentTraining.ContainsKey($item.UrlFr)) { continue }
    $titleKey = Normalize-Title $item.Title
    $titleFrKey = Normalize-Title $item.TitleFr
    if (($titleKey -and $sourceTrainingTitles.ContainsKey($titleKey)) -or ($titleFrKey -and $sourceTrainingTitles.ContainsKey($titleFrKey))) {
        $urlMismatchTraining += "- $($item.Title) - $($item.Url)"
        continue
    }
    $class = Get-ReviewClass $Item
    if ($knownTraining.ContainsKey($item.Url) -or $knownTraining.ContainsKey($item.UrlFr)) {
        $reviewTraining += "- Archived on Atlas sitemap, not on current list [$class]: $($item.Title) - $($item.Url)"
    }
    else {
        $reviewTraining += "- Not found on Atlas [$class]: $($item.Title) - $($item.Url)"
    }
}

$reviewEvents = @()
$urlMismatchEvents = @()
foreach ($item in $kioskEvents) {
    if ($currentEvents.ContainsKey($item.Url) -or $currentEvents.ContainsKey($item.UrlFr)) { continue }
    $titleKey = Normalize-Title $item.Title
    $titleFrKey = Normalize-Title $item.TitleFr
    if (($titleKey -and $sourceEventTitles.ContainsKey($titleKey)) -or ($titleFrKey -and $sourceEventTitles.ContainsKey($titleFrKey))) {
        $urlMismatchEvents += "- $($item.Title) - $($item.Url)"
        continue
    }
    $class = Get-ReviewClass $Item
    if ($knownEvents.ContainsKey($item.Url) -or $knownEvents.ContainsKey($item.UrlFr)) {
        $reviewEvents += "- Archived on Atlas sitemap, not on current list [$class]: $($item.Title) - $($item.Url)"
    }
    else {
        $reviewEvents += "- Not found on Atlas [$class]: $($item.Title) - $($item.Url)"
    }
}

Write-Output "# Events/Training snapshot"
Write-Output ""
Write-Output "Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Write-Output "Kiosk: $KioskPath"
Write-Output "Current Atlas training links: $($currentTraining.Count)"
Write-Output "Current Atlas event links: $($currentEvents.Count)"
Write-Output "Kiosk training entries: $($kioskTraining.Count)"
Write-Output "Kiosk event entries: $($kioskEvents.Count)"
if (-not $RenderPreviews) {
    Write-Output "Card previews: plain HTML only (use -RenderPreviews for blurbs)"
}
elseif ($browser) {
    Write-Output "Card previews: plain HTML, rendered with $browser when needed"
}
else {
    Write-Output "Card previews: plain HTML only (no Chrome or Edge found)"
}
Write-Output ""

Write-Bucket "Missing from kiosk - training (verify date, then add only valid ones)" $missingTraining
Write-Bucket "Missing from kiosk - training details" $missingTrainingDetails
Write-Bucket "Missing from kiosk - events (verify date, then add only valid ones)" $missingEvents
Write-Bucket "Missing from kiosk - events details" $missingEventDetails
Write-Bucket "In kiosk but not on current Atlas pages - training (review class in brackets)" $reviewTraining
Write-Bucket "In kiosk but not on current Atlas pages - events (review class in brackets)" $reviewEvents
Write-Bucket "Same item, different URL - training (no action by default)" $urlMismatchTraining
Write-Bucket "Same item, different URL - events (no action by default)" $urlMismatchEvents

if ($VerifyUrls) {
    Write-Output "## URL verification"
    $urlsToVerify = @()
    foreach ($item in @($kioskTraining) + @($kioskEvents)) {
        if ($item.UrlRaw) { $urlsToVerify += $item.UrlRaw }
        if ($item.UrlFrRaw) { $urlsToVerify += $item.UrlFrRaw }
    }
    foreach ($url in @($urlsToVerify | Sort-Object -Unique)) {
        Write-Output (Test-Url $url)
    }
    Write-Output ""
}

Write-Bucket "Source fetch failures" $failures
Write-Output "No files were changed by this snapshot."
