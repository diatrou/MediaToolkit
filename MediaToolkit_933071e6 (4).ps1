# ==========================================
# ΕΡΓΑΛΕΙΟ ΕΠΕΞΕΡΓΑΣΙΑΣ BINTEO & ΗΧΟΥ (FFMPEG TOOLKIT)
# ==========================================

# --- ΣΥΝΑΡΤΗΣΕΙΣ ΕΙΔΟΠΟΙΗΣΕΩΝ (SYSTEM TOAST NOTIFICATIONS) ---
function Send-WindowsNotification ($title, $message, $type = "Success") {
    try {
        [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
        [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]

        $template = @"
<toast>
    <visual>
        <binding template="ToastGeneric">
            <text>$title</text>
            <text>$message</text>
        </binding>
    </visual>
</toast>
"@
        $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
        $xml.LoadXml($template)
        $toast = [Windows.UI.Notifications.ToastNotification]::new($xml)
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier("FFmpeg Toolkit").Show($toast)
    } catch {
        if ($type -eq "Success") {
            [Console]::Beep(1000, 150)
            Start-Sleep -Milliseconds 100
            [Console]::Beep(1000, 150)
        } else {
            [Console]::Beep(400, 500)
        }
    }
}

function Notify-Success ($msg = "Η διεργασία ολοκληρώθηκε με επιτυχία!") {
    Send-WindowsNotification -title "FFmpeg Toolkit - Επιτυχία" -message $msg -type "Success"
}

function Notify-Error ($msg = "Προέκυψε σφάλμα κατά την εκτέλεση.") {
    Send-WindowsNotification -title "FFmpeg Toolkit - Σφάλμα" -message $msg -type "Error"
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = $PSScriptRoot }
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = Get-Location }

$configFile    = Join-Path $scriptDir "config.json"
$changelogFile = Join-Path $scriptDir "changelog.json"

$defaultChangelog = @(
    @{ Version = "202611290240"; Date = "29/11/2026 02:40"; Description = "Προσθήκη επιλογής ενιαίου logo σε όλη τη διάρκεια του συνενωμένου βίντεο (με ακριβή διάρκεια για Fade-Out) ή συνδυασμού με schedules ανά τμήμα." },
    @{ Version = "202611290235"; Date = "29/11/2026 02:35"; Description = "Υπολογισμός Logo Schedules ανά τμήμα με αυτόματη προσαρμογή στο συνενωμένο timeline (Pipelines 9-10) και προσθήκη Schedules/Fade-Out Banner στο Preview." },
    @{ Version = "202611290053"; Date = "29/11/2026 00:53"; Description = "Προσθήκη ιστορικού αλλαγών (επιλογή H/Η) με δυνατότητα καταχώρησης και εμφάνιση έκδοσης στον τίτλο." },
    @{ Version = "202611290042"; Date = "29/11/2026 00:42"; Description = "Αναβάθμιση Pipelines 7-10 σε 3 φάσεις (πρώτα επιδιορθώσεις, έπειτα χρόνοι αποκοπής, τέλος αυτόματη εξαγωγή/συνένωση)." },
    @{ Version = "202611290029"; Date = "29/11/2026 00:29"; Description = "Διόρθωση φίλτρων Banner στην τελική κωδικοποίηση, ασφαλές Preview (preview_raw.jpg), season_text.txt και έλεγχος streams ήχου." }
)

# Προεπιλεγμένες τιμές
$defaultFFmpeg         = "C:\Users\Δημήτρης\Downloads\ffmpeg-2026-08-06-git-95c43d7df7-essentials_build\bin\ffmpeg.exe"
$defaultFFprobe        = "C:\Users\Δημήτρης\Downloads\ffmpeg-2026-08-06-git-95c43d7df7-essentials_build\bin\ffprobe.exe"
$defaultLogoDir        = "C:\Users\Δημήτρης\Desktop"
$defaultFadeOut        = "00:00:05.000"
$defaultPosition       = "99:79"
$defaultLogoWidth      = "196"
$defaultLogoOpacity    = "100"
$defaultLogoSchedules  = @(@{ File = ""; Start = "00:00:00.000"; Duration = "99:59:59.000"; FadeIn = "0"; FadeOut = "0" })
$defaultBannerPosition = "314:79"
$defaultBannerWidth    = "220"
$defaultBannerHeight   = "50"
$defaultBannerOpacity  = "100"
$defaultPreviewTime    = "00:00:05.000"

function Convert-TimeToSeconds ($timeStr) {
    if ([string]::IsNullOrWhiteSpace($timeStr)) { return 0.0 }
    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    if ($timeStr -match '^\d+(\.\d+)?$') { return [double]::Parse($timeStr, $culture) }
    
    try {
        # Αν η συμβολοσειρά είναι της μορφής mm:ss.fff ή hh:mm:ss.fff
        $parts = $timeStr.Split(':')
        if ($parts.Length -eq 2) {
            # Μορφή mm:ss.fff
            $m = [double]::Parse($parts[0], $culture)
            $s = [double]::Parse($parts[1], $culture)
            return ($m * 60) + $s
        }
        elseif ($parts.Length -eq 3) {
            # Μορφή hh:mm:ss.fff
            $h = [double]::Parse($parts[0], $culture)
            $m = [double]::Parse($parts[1], $culture)
            $s = [double]::Parse($parts[2], $culture)
            return ($h * 3600) + ($m * 60) + $s
        }
        
        # Εναλλακτική προσπάθεια με TimeSpan αν αποτύχουν τα παραπάνω
        $ts = [TimeSpan]::Parse($timeStr, $culture)
        return $ts.TotalSeconds
    } catch {
        return 0.0
    }
}

function Convert-SecondsToTime ([double]$totalSeconds) {
    if ($totalSeconds -lt 0) { $totalSeconds = 0.0 }
    $ts = [TimeSpan]::FromSeconds($totalSeconds)
    $totalHours = [int][math]::Floor($ts.TotalHours)
    return ("{0:00}:{1:00}:{2:00}.{3:000}" -f $totalHours, $ts.Minutes, $ts.Seconds, $ts.Milliseconds)
}

function Get-VideoEncodingOptions {
    $encoderOutput = & "$script:ffmpegPath" -hide_banner -encoders 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Δεν ήταν δυνατή η ανάγνωση των διαθέσιμων encoders από το FFmpeg."
    }

    $availableEncoders = @{}
    foreach ($line in $encoderOutput) {
        if ("$line" -match '^\s*V\S{5}\s+(\S+)') {
            $availableEncoders[$matches[1]] = $true
        }
    }

    $softwareProfiles = @(
        @{ Encoder = "libx264"; Label = "H.264 / libx264 (ευρεία συμβατότητα)"; Preset = "fast"; Quality = "23"; QualityOption = "-crf"; Default = $true },
        @{ Encoder = "libx265"; Label = "H.265 / libx265 (μικρότερα αρχεία, πιο αργή κωδικοποίηση)"; Preset = "fast"; Quality = "28"; QualityOption = "-crf"; Default = $false }
    )
    $gpuProfiles = @(
        @{ Encoder = "h264_nvenc"; Label = "H.264 / NVIDIA NVENC"; Preset = "p4"; Quality = "23"; QualityOption = "-cq"; Default = $true },
        @{ Encoder = "hevc_nvenc"; Label = "H.265 / NVIDIA NVENC"; Preset = "p4"; Quality = "28"; QualityOption = "-cq"; Default = $false },
        @{ Encoder = "h264_qsv"; Label = "H.264 / Intel Quick Sync"; Preset = "medium"; Quality = "23"; QualityOption = "-global_quality"; Default = $false },
        @{ Encoder = "hevc_qsv"; Label = "H.265 / Intel Quick Sync"; Preset = "medium"; Quality = "28"; QualityOption = "-global_quality"; Default = $false },
        @{ Encoder = "h264_amf"; Label = "H.264 / AMD AMF"; Preset = "balanced"; Quality = "23"; QualityOption = "-qp_p"; Default = $false },
        @{ Encoder = "hevc_amf"; Label = "H.265 / AMD AMF"; Preset = "balanced"; Quality = "28"; QualityOption = "-qp_p"; Default = $false }
    )

    $useGpu = Read-Host "Επιτάχυνση κωδικοποίησης μέσω GPU; (Y/N, προεπιλογή N)"
    $useGpu = $useGpu -match '^[YyΝν]$'
    $profiles = if ($useGpu) { $gpuProfiles } else { $softwareProfiles }
    $profiles = @($profiles | Where-Object { $availableEncoders.ContainsKey($_.Encoder) })

    if ($profiles.Count -eq 0) {
        $kind = if ($useGpu) { "GPU" } else { "software" }
        throw "Δεν βρέθηκε διαθέσιμος encoder $kind συμβατός με τις επιλογές του script."
    }
    if (-not ($profiles | Where-Object { $_.Default })) { $profiles[0].Default = $true }

    $encoderKind = if ($useGpu) { "GPU" } else { "software" }
    Write-Host "`nΔιαθέσιμοι encoders ${encoderKind}:" -ForegroundColor Cyan
    for ($i = 0; $i -lt $profiles.Count; $i++) {
        $defaultText = if ($profiles[$i].Default) { " [ΠΡΟΕΠΙΛΟΓΗ]" } else { "" }
        Write-Host (" {0}. {1} — preset {2}, {3} {4}{5}" -f ($i + 1), $profiles[$i].Label, $profiles[$i].Preset, $profiles[$i].QualityOption, $profiles[$i].Quality, $defaultText)
    }

    $profileIndex = 0
    if ($profiles.Count -gt 1) {
        while ($true) {
            $selection = Read-Host "Επιλέξτε encoder (Enter για προεπιλογή)"
            if ([string]::IsNullOrWhiteSpace($selection)) { break }
            if ($selection -match '^\d+$' -and [int]$selection -ge 1 -and [int]$selection -le $profiles.Count) {
                $profileIndex = [int]$selection - 1
                break
            }
            Write-Host "Μη έγκυρη επιλογή." -ForegroundColor Red
        }
    }

    $profile = $profiles[$profileIndex]
    $encodingArgs = @("-c:v", $profile.Encoder)
    if ($profile.QualityOption -eq "-crf") {
        $presetOptions = @("ultrafast", "superfast", "veryfast", "faster", "fast", "medium", "slow", "slower", "veryslow", "placebo")
        Write-Host "`nPresets: $($presetOptions -join ', ') (προεπιλογή: $($profile.Preset))" -ForegroundColor Gray
        $preset = Read-Host "Preset (Enter για $($profile.Preset))"
        if ([string]::IsNullOrWhiteSpace($preset)) { $preset = $profile.Preset }
        if ($preset -notin $presetOptions) { throw "Μη έγκυρο preset: $preset" }

        $quality = Read-Host "CRF 0-51 (Enter για $($profile.Quality))"
        if ([string]::IsNullOrWhiteSpace($quality)) { $quality = $profile.Quality }
        if ($quality -notmatch '^\d+$' -or [int]$quality -lt 0 -or [int]$quality -gt 51) {
            throw "Το CRF πρέπει να είναι ακέραιος από 0 έως 51."
        }
        $encodingArgs += @("-preset", $preset, "-crf", $quality)
    } else {
        if ($profile.Encoder -match '_nvenc$') {
            $presetOptions = @("p1", "p2", "p3", "p4", "p5", "p6", "p7")
        } elseif ($profile.Encoder -match '_qsv$') {
            $presetOptions = @("veryfast", "faster", "fast", "medium", "slow", "slower", "veryslow")
        } else {
            $presetOptions = @("speed", "balanced", "quality")
        }
        Write-Host "`nPresets/quality modes: $($presetOptions -join ', ') (προεπιλογή: $($profile.Preset))" -ForegroundColor Gray
        $preset = Read-Host "Preset/quality mode (Enter για $($profile.Preset))"
        if ([string]::IsNullOrWhiteSpace($preset)) { $preset = $profile.Preset }
        if ($preset -notin $presetOptions) { throw "Μη έγκυρο preset/quality mode: $preset" }

        $quality = Read-Host "Τιμή ποιότητας 0-51 (Enter για $($profile.Quality))"
        if ([string]::IsNullOrWhiteSpace($quality)) { $quality = $profile.Quality }
        if ($quality -notmatch '^\d+$' -or [int]$quality -lt 0 -or [int]$quality -gt 51) {
            throw "Η τιμή ποιότητας πρέπει να είναι ακέραιος από 0 έως 51."
        }

        if ($profile.Encoder -match '_nvenc$') {
            $encodingArgs += @("-preset", $preset, "-rc", "vbr", $profile.QualityOption, $quality, "-b:v", "0")
        } elseif ($profile.Encoder -match '_qsv$') {
            $encodingArgs += @("-preset", $preset, $profile.QualityOption, $quality)
        } else {
            $encodingArgs += @("-quality", $preset, "-qp_i", $quality, $profile.QualityOption, $quality)
        }
    }

    if ($useGpu) {
        $testArgs = @("-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i", "color=c=black:s=128x128:r=1", "-frames:v", "1") + $encodingArgs + @("-f", "null", "-")
        & "$script:ffmpegPath" @testArgs
        if ($LASTEXITCODE -ne 0) {
            throw "Ο encoder $($profile.Encoder) δεν μπόρεσε να αρχικοποιηθεί. Ελέγξτε την υποστήριξη GPU/driver και δοκιμάστε ξανά."
        }
    }

    Write-Host "Επιλεγμένος encoder: $($profile.Encoder)" -ForegroundColor Green
    return ,$encodingArgs
}

function Read-CutRange ($videoLabel = $null) {
    if (-not [string]::IsNullOrWhiteSpace($videoLabel)) {
        Write-Host "`n>>> Καταχώρηση χρόνων αποκοπής για: $videoLabel" -ForegroundColor Cyan
    }
    while ($true) {
        $startTime = Read-Host "Χρόνος τέλους διαφημίσεων αρχής (δηλαδή 00:02.635)"
        $endTime = Read-Host "Χρόνος έναρξης διαφημίσεων τέλους (δηλαδή 00:30:39.634)"
        $timePattern = '^(?:\d+(?:\.\d+)?|\d+:\d+(?:\.\d+)?|\d+:\d+:\d+(?:\.\d+)?)$'
        if ($startTime -notmatch $timePattern -or $endTime -notmatch $timePattern) {
            Write-Host "Χρησιμοποιήστε δευτερόλεπτα, mm:ss ή hh:mm:ss." -ForegroundColor Red
            continue
        }
        $startSeconds = Convert-TimeToSeconds $startTime
        $endSeconds = Convert-TimeToSeconds $endTime
        if ($startSeconds -ge 0 -and $endSeconds -gt $startSeconds) {
            return @{ Start = $startTime; End = $endTime; StartSeconds = $startSeconds; EndSeconds = $endSeconds }
        }
        Write-Host "Οι χρόνοι δεν είναι έγκυροι ή ο χρόνος τέλους δεν είναι μετά τον χρόνο αρχής." -ForegroundColor Red
    }
}

function Load-Config {
    if (Test-Path -LiteralPath $configFile) {
        try {
            $config = Get-Content -LiteralPath $configFile -Raw | ConvertFrom-Json
            $script:ffmpegPath     = if ($config.ffmpegPath)     { $config.ffmpegPath }     else { $defaultFFmpeg }
            $script:ffprobePath    = if ($config.ffprobePath)    { $config.ffprobePath }    else { $defaultFFprobe }
            $script:logoDirPath    = if ($config.logoDirPath)    { $config.logoDirPath }    else { $defaultLogoDir }
            $script:logoFadeOut    = if ($config.logoFadeOut)    { $config.logoFadeOut }    else { $defaultFadeOut }
            $script:logoPosition   = if ($config.logoPosition)   { $config.logoPosition }   else { $defaultPosition }
            $script:logoWidth      = if ($config.logoWidth)      { $config.logoWidth }      else { $defaultLogoWidth }
            $script:logoOpacity    = if ($config.logoOpacity)    { $config.logoOpacity }    else { $defaultLogoOpacity }
            $script:logoSchedules  = if ($config.logoSchedules)  { @($config.logoSchedules) }  else { $defaultLogoSchedules }
            $script:bannerPosition = if ($config.bannerPosition) { $config.bannerPosition } else { $defaultBannerPosition }
            $script:bannerWidth    = if ($config.bannerWidth)    { $config.bannerWidth }    else { $defaultBannerWidth }
            $script:bannerHeight   = if ($config.bannerHeight)   { $config.bannerHeight }   else { $defaultBannerHeight }
            $script:bannerOpacity  = if ($config.bannerOpacity)  { $config.bannerOpacity }  else { $defaultBannerOpacity }
            $script:previewTime    = if ($config.previewTime)    { $config.previewTime }    else { $defaultPreviewTime }
        } catch {
            $script:ffmpegPath     = $defaultFFmpeg
            $script:ffprobePath    = $defaultFFprobe
            $script:logoDirPath    = $defaultLogoDir
            $script:logoFadeOut    = $defaultFadeOut
            $script:logoPosition   = $defaultPosition
            $script:logoWidth      = $defaultLogoWidth
            $script:logoOpacity    = $defaultLogoOpacity
            $script:logoSchedules  = $defaultLogoSchedules
            $script:bannerPosition = $defaultBannerPosition
            $script:bannerWidth    = $defaultBannerWidth
            $script:bannerHeight   = $defaultBannerHeight
            $script:bannerOpacity  = $defaultBannerOpacity
            $script:previewTime    = $defaultPreviewTime
        }
    } else {
        $script:ffmpegPath     = $defaultFFmpeg
        $script:ffprobePath    = $defaultFFprobe
        $script:logoDirPath    = $defaultLogoDir
        $script:logoFadeOut    = $defaultFadeOut
        $script:logoPosition   = $defaultPosition
        $script:logoWidth      = $defaultLogoWidth
        $script:logoOpacity    = $defaultLogoOpacity
        $script:logoSchedules  = $defaultLogoSchedules
        $script:bannerPosition = $defaultBannerPosition
        $script:bannerWidth    = $defaultBannerWidth
        $script:bannerHeight   = $defaultBannerHeight
        $script:bannerOpacity  = $defaultBannerOpacity
        $script:previewTime    = $defaultPreviewTime
    }
}

function Save-Config {
    $configData = @{
        ffmpegPath     = $script:ffmpegPath
        ffprobePath    = $script:ffprobePath
        logoDirPath    = $script:logoDirPath
        logoFadeOut    = $script:logoFadeOut
        logoPosition   = $script:logoPosition
        logoWidth      = $script:logoWidth
        logoOpacity    = $script:logoOpacity
        logoSchedules  = $script:logoSchedules
        bannerPosition = $script:bannerPosition
        bannerWidth    = $script:bannerWidth
        bannerHeight   = $script:bannerHeight
        bannerOpacity  = $script:bannerOpacity
        previewTime    = $script:previewTime
    }
    $configData | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $configFile -Encoding utf8
    Write-Host "`nΤο αρχείο config.json ενημερώθηκε επιτυχώς στη διαδρομή: $configFile" -ForegroundColor Green
    Notify-Success "Οι ρυθμίσεις αποθηκεύτηκαν επιτυχώς."
    Start-Sleep -Seconds 1
}

function Load-Changelog {
    $byVersion = @{}
    if (Test-Path -LiteralPath $changelogFile) {
        try {
            $raw = Get-Content -LiteralPath $changelogFile -Raw | ConvertFrom-Json
            foreach ($item in @($raw)) {
                if ($item -and $item.Version) {
                    $byVersion["$($item.Version)"] = @{
                        Version     = "$($item.Version)"
                        Date        = "$($item.Date)"
                        Description = "$($item.Description)"
                    }
                }
            }
        } catch {
            # Αγνόηση κατεστραμμένου αρχείου και επαναφορά από τις προεπιλογές
        }
    }

    $addedDefaults = $false
    foreach ($def in $defaultChangelog) {
        if (-not $byVersion.ContainsKey($def.Version)) {
            $byVersion[$def.Version] = @{
                Version     = $def.Version
                Date        = $def.Date
                Description = $def.Description
            }
            $addedDefaults = $true
        }
    }

    $sorted = @($byVersion.Values | Sort-Object { $_.Version } -Descending)
    if ((-not (Test-Path -LiteralPath $changelogFile)) -or $addedDefaults) {
        ConvertTo-Json -InputObject @($sorted) -Depth 4 | Set-Content -LiteralPath $changelogFile -Encoding utf8
    }
    return ,$sorted
}

function Save-Changelog ($entries) {
    $sorted = @($entries | Sort-Object { $_.Version } -Descending)
    ConvertTo-Json -InputObject @($sorted) -Depth 4 | Set-Content -LiteralPath $changelogFile -Encoding utf8
}

function Get-LatestVersion {
    $entries = Load-Changelog
    if ($entries -and $entries.Count -gt 0 -and $entries[0].Version) {
        return $entries[0].Version
    }
    return $defaultChangelog[0].Version
}

function Show-Changelog {
    while ($true) {
        Clear-Host
        $entries = Load-Changelog
        $latestVer = if ($entries.Count -gt 0) { $entries[0].Version } else { "-" }

        Write-Host "`n========================================================" -ForegroundColor Cyan
        Write-Host "      ΙΣΤΟΡΙΚΟ ΑΛΛΑΓΩΝ & ΕΚΔΟΣΕΙΣ (v$latestVer)      " -ForegroundColor Cyan
        Write-Host "========================================================" -ForegroundColor Cyan

        if ($entries.Count -eq 0) {
            Write-Host " Δεν υπάρχουν καταχωρημένες αλλαγές." -ForegroundColor Yellow
        } else {
            for ($i = 0; $i -lt $entries.Count; $i++) {
                $e = $entries[$i]
                $tag = if ($i -eq 0) { " [ΤΡΕΧΟΥΣΑ]" } else { "" }
                $color = if ($i -eq 0) { "Green" } else { "Gray" }
                Write-Host (" [{0}] {1} ({2}){3}" -f ($i + 1), $e.Version, $e.Date, $tag) -ForegroundColor $color
                Write-Host ("     {0}" -f $e.Description) -ForegroundColor White
            }
        }

        Write-Host "--------------------------------------------------------" -ForegroundColor Cyan
        Write-Host " 1. Προσθήκη νέας αλλαγής"
        Write-Host " Q. Επιστροφή στο κυρίως μενού"
        Write-Host "========================================================" -ForegroundColor Cyan

        $opt = Read-Host "Επιλέξτε ενέργεια (1 ή Q)"
        if ($opt -eq 'q' -or $opt -eq 'Q') { break }

        if ($opt -eq "1") {
            $dateInput = Read-Host "`nΗμερομηνία & ώρα (dd/MM/yyyy HH:mm ή yyyyMMddHHmm, Enter για τώρα)"
            $dateInput = $dateInput.Trim()
            $dt = [DateTime]::MinValue

            if ([string]::IsNullOrWhiteSpace($dateInput)) {
                $dt = Get-Date
            } else {
                $formats = @("yyyyMMddHHmm", "dd/MM/yyyy HH:mm", "d/M/yyyy HH:mm", "dd/MM/yyyy H:mm", "d/M/yyyy H:mm", "yyyy-MM-dd HH:mm")
                $parsed = [DateTime]::TryParseExact($dateInput, $formats, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$dt)
                if (-not $parsed) {
                    Write-Host "Μη έγκυρη μορφή ημερομηνίας/ώρας. Χρησιμοποιήστε π.χ. 29/11/2026 00:52 ή 202611290052." -ForegroundColor Red
                    Start-Sleep -Seconds 2
                    continue
                }
            }

            $desc = Read-Host "Περιγραφή αλλαγής"
            if ([string]::IsNullOrWhiteSpace($desc)) {
                Write-Host "Η καταχώρηση ακυρώθηκε επειδή δεν δόθηκε περιγραφή." -ForegroundColor Yellow
                Start-Sleep -Seconds 2
                continue
            }

            $verStr = $dt.ToString("yyyyMMddHHmm")
            $dateStr = $dt.ToString("dd/MM/yyyy HH:mm")

            $updated = @($entries | Where-Object { $_.Version -ne $verStr })
            $updated += @{
                Version     = $verStr
                Date        = $dateStr
                Description = $desc.Trim()
            }
            Save-Changelog $updated
            Write-Host "`nΗ αλλαγή αποθηκεύτηκε επιτυχώς! Νέα έκδοση: $verStr" -ForegroundColor Green
            Notify-Success "Καταχωρήθηκε νέα αλλαγή (Έκδοση $verStr)."
            Start-Sleep -Seconds 1
        }
    }
}

# --- ΣΥΝΑΡΤΗΣΕΙΣ ΡΥΘΜΙΣΕΩΝ ---
function Set-FFmpegPath {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "             ΡΥΘΜΙΣΗ ΔΙΑΔΡΟΜΗΣ FFMPEG                    " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχουσα διαδρομή FFmpeg: $script:ffmpegPath" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε τη νέα διαδρομή για το ffmpeg.exe (Enter για διατήρηση)"
    $newVal = $newVal.Trim('"').Trim("'")
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        if (Test-Path -LiteralPath $newVal) {
            $script:ffmpegPath = $newVal
            Save-Config
        } else {
            Write-Host "Σφάλμα: Το αρχείο δεν βρέθηκε στη συγκεκριμένη διαδρομή!" -ForegroundColor Red
            Notify-Error "Το αρχείο FFmpeg δεν βρέθηκε."
            Start-Sleep -Seconds 2
        }
    }
}

function Set-FFprobePath {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "             ΡΥΘΜΙΣΗ ΔΙΑΔΡΟΜΗΣ FFPROBE                   " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχουσα διαδρομή FFprobe: $script:ffprobePath" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε τη νέα διαδρομή για το ffprobe.exe (Enter για διατήρηση)"
    $newVal = $newVal.Trim('"').Trim("'")
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        if (Test-Path -LiteralPath $newVal) {
            $script:ffprobePath = $newVal
            Save-Config
        } else {
            Write-Host "Σφάλμα: Το αρχείο δεν βρέθηκε στη συγκεκριμένη διαδρομή!" -ForegroundColor Red
            Notify-Error "Το αρχείο FFprobe δεν βρέθηκε."
            Start-Sleep -Seconds 2
        }
    }
}

function Set-LogoDirPath {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "           ΡΥΘΜΙΣΗ ΦΑΚΕΛΟΥ ΛOΓΟΤΥΠΩΝ                     " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχων φάκελος Λογοτύπων: $script:logoDirPath" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε το νέο φάκελο λογοτύπων (Enter για διατήρηση)"
    $newVal = $newVal.Trim('"').Trim("'")
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        if (Test-Path -LiteralPath $newVal -PathType Container) {
            $script:logoDirPath = $newVal
            Save-Config
        } else {
            Write-Host "Σφάλμα: Ο φάκελος δεν υπάρχει!" -ForegroundColor Red
            Notify-Error "Ο φάκελος λογοτύπων δεν υπάρχει."
            Start-Sleep -Seconds 2
        }
    }
}

function Set-LogoFadeOut {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "         ΡΥΘΜΙΣΗ ΧΡΟΝΟΥ FADE-OUT BANNER                 " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχων χρόνος Fade-Out Banner: $script:logoFadeOut" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε νέο χρόνο Fade-Out στη μορφή HH:MM:SS.mmm (Enter για διατήρηση: $script:logoFadeOut)"
    $newVal = $newVal.Trim('"').Trim("'")
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        $script:logoFadeOut = $newVal
        Save-Config
    }
}

function Set-LogoPosition {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "     [LOGO] ΡΥΘΜΙΣΗ ΘΕΣΗΣ (X:Y)                         " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχουσα θέση Logo: $script:logoPosition" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε νέα θέση στη μορφή X:Y (Enter για διατήρηση: $script:logoPosition)"
    $newVal = $newVal.Trim('"').Trim("'").Trim()
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        if ($newVal -match '^\d+:\d+$') {
            $script:logoPosition = $newVal
            Save-Config
        } else {
            Write-Host "Σφάλμα: Η μορφή πρέπει να είναι X:Y (π.χ. 99:79)!" -ForegroundColor Red
            Notify-Error "Λανθασμένη μορφή θέσης logo."
            Start-Sleep -Seconds 2
        }
    }
}

function Set-LogoWidth {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "     [LOGO] ΡΥΘΜΙΣΗ ΠΛΑΤΟΥΣ (PX)                        " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχον πλάτος Logo: $script:logoWidth px" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε νέο πλάτος σε pixels (Enter για διατήρηση: $script:logoWidth)"
    $newVal = $newVal.Trim('"').Trim("'").Trim()
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        if ($newVal -match '^\d+$') {
            $script:logoWidth = $newVal
            Save-Config
        } else {
            Write-Host "Σφάλμα: Η τιμή πρέπει να είναι αριθμός!" -ForegroundColor Red
            Notify-Error "Μη έγκυρο πλάτος logo."
            Start-Sleep -Seconds 2
        }
    }
}

function Set-LogoOpacity {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "     [LOGO] ΡΥΘΜΙΣΗ ΔΙΑΦΑΝΕΙΑΣ (0 - 100)               " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχουσα διαφάνεια Logo: $script:logoOpacity %" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε ποσοστό αδιαφάνειας 0-100 (Enter για διατήρηση: $script:logoOpacity)"
    $newVal = $newVal.Trim('"').Trim("'").Trim()
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        if ($newVal -match '^\d+$' -and [int]$newVal -ge 0 -and [int]$newVal -le 100) {
            $script:logoOpacity = $newVal
            Save-Config
        } else {
            Write-Host "Σφάλμα: Εισάγετε ακέραιο αριθμό από 0 έως 100!" -ForegroundColor Red
            Notify-Error "Μη έγκυρο ποσοστό διαφάνειας logo."
            Start-Sleep -Seconds 2
        }
    }
}

function Select-LogoFile {
    if (-not (Test-Path -LiteralPath $script:logoDirPath)) {
        Write-Host "Σφάλμα: Ο φάκελος λογοτύπων δεν υπάρχει: $script:logoDirPath" -ForegroundColor Red
        Notify-Error "Ο φάκελος λογοτύπων δεν βρέθηκε."
        Start-Sleep -Seconds 2
        return $null
    }

    $logoFiles = Get-ChildItem -LiteralPath $script:logoDirPath -File | Where-Object { $_.Extension -match '\.(mp4|mkv|mov|avi|ts|jpg|jpeg|png)$' }

    if ($logoFiles.Count -eq 0) {
        Write-Host "Δεν βρέθηκαν αρχεία βίντεο ή εικόνων λογοτύπου στον φάκελο: $script:logoDirPath" -ForegroundColor Red
        Notify-Error "Δεν βρέθηκαν λογότυπα στον φάκελο."
        Start-Sleep -Seconds 2
        return $null
    }

    Write-Host "`n--- Διαθέσιμα Αρχεία Λογοτύπου (Βίντεο & Εικόνες) ---" -ForegroundColor Cyan
    for ($i = 0; $i -lt $logoFiles.Count; $i++) {
        Write-Host " [$($i + 1)] $($logoFiles[$i].Name)" -ForegroundColor Yellow
    }

    while ($true) {
        $selection = Read-Host "Επιλέξτε αριθμό αρχείου λογοτύπου (1-$($logoFiles.Count))"
        if ($selection -match '^\d+$') {
            $index = [int]$selection - 1
            if ($index -ge 0 -and $index -lt $logoFiles.Count) {
                return $logoFiles[$index].FullName
            }
        }
        Write-Host "Μη έγκυρη επιλογή. Παρακαλώ προσπαθήστε ξανά." -ForegroundColor Red
    }
}

function Set-LogoSchedules {
    while ($true) {
        Clear-Host
        Write-Host "`n========================================================" -ForegroundColor Yellow
        Write-Host "     [LOGO] ΔΙΑΧΕΙΡΙΣΗ ΧΡΟΝΙΚΩΝ ΔΙΑΣΤΗΜΑΤΩΝ & LOGO      " -ForegroundColor Yellow
        Write-Host "========================================================" -ForegroundColor Yellow
        Write-Host "Τρέχοντα χρονικά διαστήματα και αρχεία logo:" -ForegroundColor Cyan
        
        for ($i = 0; $i -lt $script:logoSchedules.Count; $i++) {
            $s = $script:logoSchedules[$i]
            $fileName = if ($s.File) { [System.IO.Path]::GetFileName($s.File) } else { "[Εξ 'ορισμού]" }
            Write-Host " [$($i+1)] Αρχείο: $fileName | Έναρξη: $($s.Start) | Διάρκεια: $($s.Duration) | Fade-In: $($s.FadeIn)s | Fade-Out: $($s.FadeOut)s" -ForegroundColor Green
        }
        
        Write-Host "--------------------------------------------------------" -ForegroundColor Cyan
        Write-Host " 1. Προσθήκη νέου χρονικού διαστήματος"
        Write-Host " 2. Επεξεργασία συγκεκριμένου διαστήματος"
        Write-Host " 3. Διαγραφή συγκεκριμένου διαστήματος"
        Write-Host " 4. Ολική επαναφορά σε 1 προεπιλεγμένο διάστημα"
        Write-Host " Q. Επιστροφή"
        Write-Host "========================================================" -ForegroundColor Cyan

        $opt = Read-Host "Επιλέξτε ενέργεια (1-4 ή Q)"

        if ($opt -eq 'q' -or $opt -eq 'Q') { break }

        switch ($opt) {
            "1" {
                Write-Host "`nΕπιλέξτε το αρχείο logo για αυτό το διάστημα:" -ForegroundColor Yellow
                $chosenLogo = Select-LogoFile
                if (-not $chosenLogo) { continue }

                $schedStart = Read-Host "Χρόνος έναρξης (π.χ. 00:00:00.000)"
                $schedDur   = Read-Host "Διάρκεια προβολής (π.χ. 00:01:30.000 ή 99:59:59.000)"
                $schedFadeI = Read-Host "Διάρκεια Fade-In σε δευτερόλεπτα (π.χ. 1)"
                $schedFadeO = Read-Host "Διάρκεια Fade-Out σε δευτερόλεπτα (π.χ. 1)"

                if ([string]::IsNullOrWhiteSpace($schedStart)) { $schedStart = "00:00:00.000" }
                if ([string]::IsNullOrWhiteSpace($schedDur))   { $schedDur = "99:59:59.000" }
                if ([string]::IsNullOrWhiteSpace($schedFadeI)) { $schedFadeI = "0" }
                if ([string]::IsNullOrWhiteSpace($schedFadeO)) { $schedFadeO = "0" }

                if ($script:logoSchedules.Count -eq 1 -and [string]::IsNullOrWhiteSpace($script:logoSchedules[0].File)) {
                    $script:logoSchedules = @(@{ File = $chosenLogo; Start = $schedStart; Duration = $schedDur; FadeIn = $schedFadeI; FadeOut = $schedFadeO })
                } else {
                    $script:logoSchedules += @{ File = $chosenLogo; Start = $schedStart; Duration = $schedDur; FadeIn = $schedFadeI; FadeOut = $schedFadeO }
                }
                Save-Config
                Write-Host "Το νέο διάστημα προστέθηκε επιτυχώς!" -ForegroundColor Green
                Start-Sleep -Seconds 1
            }
            "2" {
                $editNum = Read-Host "Εισάγετε τον αριθμό του διαστήματος προς επεξεργασία (1-$($script:logoSchedules.Count))"
                if ($editNum -match '^\d+$') {
                    $idx = [int]$editNum - 1
                    if ($idx -ge 0 -and $idx -lt $script:logoSchedules.Count) {
                        $cur = $script:logoSchedules[$idx]
                        $curFileName = if ($cur.File) { [System.IO.Path]::GetFileName($cur.File) } else { "[Κανένα]" }
                        $changeLogo = Read-Host "Αλλαγή αρχείου logo (Τρέχον: $curFileName); (Y/N, Enter για διατήρηση)"
                        $newFile = $cur.File
                        if ($changeLogo -match '^[YyΝν]$') {
                            $picked = Select-LogoFile
                            if ($picked) { $newFile = $picked }
                        }

                        $newStart = Read-Host "Νέα έναρξη (Enter για διατήρηση: $($cur.Start))"
                        $newDur   = Read-Host "Νέα διάρκεια (Enter για διατήρηση: $($cur.Duration))"
                        $newFadeI = Read-Host "Νέο Fade-In σε δευτ. (Enter για διατήρηση: $($cur.FadeIn))"
                        $newFadeO = Read-Host "Νέο Fade-Out σε δευτ. (Enter για διατήρηση: $($cur.FadeOut))"

                        $script:logoSchedules[$idx] = @{
                            File     = $newFile
                            Start    = if ([string]::IsNullOrWhiteSpace($newStart)) { $cur.Start } else { $newStart.Trim() }
                            Duration = if ([string]::IsNullOrWhiteSpace($newDur)) { $cur.Duration } else { $newDur.Trim() }
                            FadeIn   = if ([string]::IsNullOrWhiteSpace($newFadeI)) { $cur.FadeIn } else { $newFadeI.Trim() }
                            FadeOut  = if ([string]::IsNullOrWhiteSpace($newFadeO)) { $cur.FadeOut } else { $newFadeO.Trim() }
                        }
                        Save-Config
                        Write-Host "Το διάστημα ενημερώθηκε επιτυχώς!" -ForegroundColor Green
                    } else {
                        Write-Host "Μη έγκυρος αριθμός." -ForegroundColor Red
                    }
                }
                Start-Sleep -Seconds 1
            }
            "3" {
                if ($script:logoSchedules.Count -le 1) {
                    Write-Host "Υπάρχει μόνο 1 διάστημα. Δεν μπορείτε να διαγράψετε άλλο." -ForegroundColor Yellow
                    Start-Sleep -Seconds 2
                    continue
                }

                $delNum = Read-Host "Εισάγετε τον αριθμό του διαστήματος που θέλετε να διαγράψετε (1-$($script:logoSchedules.Count))"
                if ($delNum -match '^\d+$') {
                    $idx = [int]$delNum - 1
                    if ($idx -ge 0 -and $idx -lt $script:logoSchedules.Count) {
                        $updatedSchedules = @()
                        for ($j = 0; $j -lt $script:logoSchedules.Count; $j++) {
                            if ($j -ne $idx) {
                                $updatedSchedules += $script:logoSchedules[$j]
                            }
                        }
                        $script:logoSchedules = $updatedSchedules
                        Save-Config
                        Write-Host "Το διάστημα διαγράφηκε επιτυχώς! Απέμειναν $($script:logoSchedules.Count) διαστήματα." -ForegroundColor Green
                    } else {
                        Write-Host "Μη έγκυρος αριθμός." -ForegroundColor Red
                    }
                }
                Start-Sleep -Seconds 2
            }
            "4" {
                $script:logoSchedules = @(@{ File = ""; Start = "00:00:00.000"; Duration = "99:59:59.000"; FadeIn = "0"; FadeOut = "0" })
                Save-Config
                Write-Host "Έγινε επαναφορά στις προεπιλογές (1 διάστημα)." -ForegroundColor Green
                Start-Sleep -Seconds 2
            }
        }
    }
}

function Set-BannerPosition {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "     [BANNER] ΡΥΘΜΙΣΗ ΘΕΣΗΣ (X:Y)                       " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχουσα θέση Banner: $script:bannerPosition" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε νέα θέση στη μορφή X:Y (Enter για διατήρηση: $script:bannerPosition)"
    $newVal = $newVal.Trim('"').Trim("'").Trim()
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        if ($newVal -match '^\d+:\d+$') {
            $script:bannerPosition = $newVal
            Save-Config
        } else {
            Write-Host "Σφάλμα: Η μορφή πρέπει να είναι X:Y (π.χ. 314:79)!" -ForegroundColor Red
            Notify-Error "Λανθασμένη μορφή θέσης banner."
            Start-Sleep -Seconds 2
        }
    }
}

function Set-BannerWidth {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "     [BANNER] ΡΥΘΜΙΣΗ ΠΛΑΤΟΥΣ (PX)                      " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχον πλάτος Banner: $script:bannerWidth px" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε νέο πλάτος σε pixels (Enter για διατήρηση: $script:bannerWidth)"
    $newVal = $newVal.Trim('"').Trim("'").Trim()
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        if ($newVal -match '^\d+$') {
            $script:bannerWidth = $newVal
            $script:bannerHeight = [math]::Round([int]$newVal / 4.4).ToString()
            Save-Config
        } else {
            Write-Host "Σφάλμα: Η τιμή πρέπει να είναι αριθμός!" -ForegroundColor Red
            Notify-Error "Μη έγκυρο πλάτος banner."
            Start-Sleep -Seconds 2
        }
    }
}

function Set-BannerOpacity {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "     [BANNER] ΡΥΘΜΙΣΗ ΔΙΑΦΑΝΕΙΑΣ (0 - 100)              " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχουσα διαφάνεια Banner: $script:bannerOpacity %" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε ποσοστό αδιαφάνειας 0-100 (Enter για διατήρηση: $script:bannerOpacity)"
    $newVal = $newVal.Trim('"').Trim("'").Trim()
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        if ($newVal -match '^\d+$' -and [int]$newVal -ge 0 -and [int]$newVal -le 100) {
            $script:bannerOpacity = $newVal
            Save-Config
        } else {
            Write-Host "Σφάλμα: Εισάγετε ακέραιο αριθμό από 0 έως 100!" -ForegroundColor Red
            Notify-Error "Μη έγκυρο ποσοστό διαφάνειας banner."
            Start-Sleep -Seconds 2
        }
    }
}

function Set-PreviewTime {
    Write-Host "`n========================================================" -ForegroundColor Yellow
    Write-Host "       ΡΥΘΜΙΣΗ ΧΡΟΝΟΥ ΠΡΟΕΠΙΣΚΟΠΗΣΗΣ (PREVIEW)           " -ForegroundColor Yellow
    Write-Host "========================================================" -ForegroundColor Yellow
    Write-Host "Τρέχων χρόνος Preview: $script:previewTime" -ForegroundColor Gray
    Write-Host ""
    $newVal = Read-Host "Εισάγετε νέο χρόνο Preview στη μορφή HH:MM:SS.mmm (Enter για διατήρηση: $script:previewTime)"
    $newVal = $newVal.Trim('"').Trim("'").Trim()
    if (-not [string]::IsNullOrWhiteSpace($newVal)) {
        $script:previewTime = $newVal
        Save-Config
    }
}

# Αρχική φόρτωση ρυθμίσεων
Load-Config

# --- ΒOΗΘΗΤΙΚΕΣ ΣΥΝΑΡΤΗΣΕΙΣ ---
function Get-ValidInputFile ($prompt) {
    while ($true) {
        $raw = Read-Host $prompt
        $path = $raw.Trim('"').Trim("'").Trim()
        if ([string]::IsNullOrWhiteSpace($path)) { return $null }
        
        if (Test-Path -LiteralPath $path -PathType Container) {
            $mediaFiles = Get-ChildItem -LiteralPath $path -File | Where-Object { $_.Extension -match '\.(mp4|mkv|avi|mov|ts)$' }
            
            if ($mediaFiles.Count -eq 0) {
                Write-Host "Σφάλμα: Ο φάκελος δεν περιέχει υποστηριζόμενα αρχεία βίντεο!" -ForegroundColor Red
                Notify-Error "Δεν βρέθηκαν βίντεο στον επιλεγμένο φάκελο."
                Start-Sleep -Seconds 2
                continue
            }
            elseif ($mediaFiles.Count -eq 1) {
                $selected = $mediaFiles[0].FullName
                Write-Host "`n[INFO] Βρέθηκε 1 βίντεο στον φάκελο: " -NoNewline -ForegroundColor Cyan
                Write-Host "$($mediaFiles[0].Name)" -ForegroundColor Green
                return $selected
            }
            else {
                Write-Host "`n--- Βρέθηκαν $($mediaFiles.Count) αρχεία βίντεο στον φάκελο ---" -ForegroundColor Cyan
                for ($i = 0; $i -lt $mediaFiles.Count; $i++) {
                    Write-Host " [$($i + 1)] $($mediaFiles[$i].Name)" -ForegroundColor Yellow
                }
                
                while ($true) {
                    $selection = Read-Host "Επιλέξτε αριθμό βίντεο (1-$($mediaFiles.Count))"
                    if ($selection -match '^\d+$') {
                        $idx = [int]$selection - 1
                        if ($idx -ge 0 -and $idx -lt $mediaFiles.Count) {
                            $selected = $mediaFiles[$idx].FullName
                            Write-Host "`n[INFO] Επιλέξατε το αρχείο: " -NoNewline -ForegroundColor Cyan
                            Write-Host "$($mediaFiles[$idx].Name)" -ForegroundColor Green
                            return $selected
                        }
                    }
                    Write-Host "Μη έγκυρη επιλογή. Προσπαθήστε ξανά." -ForegroundColor Red
                }
            }
        }
        
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $fileName = [System.IO.Path]::GetFileName($path)
            Write-Host "`n[INFO] Επιλέχθηκε το αρχείο: " -NoNewline -ForegroundColor Cyan
            Write-Host "$fileName" -ForegroundColor Green
            return $path
        }
        
        Notify-Error "Η διαδρομή δεν υπάρχει ή δεν είναι έγκυρο αρχείο."
        Write-Host "Σφάλμα: Η διαδρομή δεν υπάρχει ή δεν είναι έγκυρο αρχείο/φάκελος!" -ForegroundColor Red
        Start-Sleep -Seconds 2
    }
}

function Get-ValidOutputDir ($defaultDir) {
    $raw = Read-Host "Διαδρομή φακέλου αποθήκευσης τελικών αρχείων (Enter για προεπιλογή: $defaultDir)"
    $path = $raw.Trim('"').Trim("'").Trim()
    if ([string]::IsNullOrWhiteSpace($path)) { return $defaultDir }
    if (-not (Test-Path -LiteralPath $path)) {
        New-Item -ItemType Directory -Path $path -Force | Out-Null
    }
    return $path
}

# --- ΑΣΦΑΛΗΣ ΔΙΑΓΡΑΦΗ ΕΝΔΙΑΜΕΣΩΝ ΑΡΧΕΙΩΝ ---
function Safe-Clear-TempFiles ($fixedFiles, $finalFiles, $mergedFile, $overlayFile, $targetOverlayPath, $additionalTempFiles = $null) {
    Write-Host "`n========================================================" -ForegroundColor Cyan
    Write-Host "           ΕΛΕΓΧΟΣ & ΚΑΘΑΡΙΣΜΟΣ ΠΡΟΣΩΡΙΝΩΝ ΑΡΧΕΙΩΝ        " -ForegroundColor Cyan
    Write-Host "========================================================" -ForegroundColor Cyan

    $hasErrors = $false

    if ($targetOverlayPath -and (-not ($overlayFile -and (Test-Path -LiteralPath $overlayFile)))) {
        Write-Host "[ΣΦΑΛΜΑ D-1] ΔΕΝ δημιουργήθηκε το τελικό αρχείο Overlay:" -ForegroundColor Red
        Write-Host "             -> $targetOverlayPath" -ForegroundColor Yellow
        $hasErrors = $true
    }

    if ($mergedFile -ne $null -and (-not (Test-Path -LiteralPath $mergedFile))) {
        Write-Host "[ΣΦΑΛΜΑ D-2] ΔΕΝ δημιουργήθηκε το συνενωμένο αρχείο (Merged):" -ForegroundColor Red
        Write-Host "             -> $mergedFile" -ForegroundColor Yellow
        $hasErrors = $true
    }

    if ($finalFiles -and $finalFiles.Count -gt 0) {
        foreach ($fn in $finalFiles) {
            if (-not (Test-Path -LiteralPath $fn)) {
                Write-Host "[ΣΦΑΛΜΑ D-3] ΔΕΝ δημιουργήθηκε το κεκομμένο αρχείο:" -ForegroundColor Red
                Write-Host "             -> $fn" -ForegroundColor Yellow
                $hasErrors = $true
            }
        }
    }

    if ($additionalTempFiles) {
        foreach ($fn in $additionalTempFiles) {
            if ($fn -and -not (Test-Path -LiteralPath $fn)) {
                Write-Host "[ΣΦΑΛΜΑ D-4] ΔΕΝ δημιουργήθηκε το προσωρινό αρχείο:" -ForegroundColor Red
                Write-Host "             -> $fn" -ForegroundColor Yellow
                $hasErrors = $true
            }
        }
    }

    if ($hasErrors) {
        Write-Host "`n--------------------------------------------------------" -ForegroundColor Red
        Write-Host "[ΠΡΟΣΤΑΣΙΑ ΑΡΧΕΙΩΝ] Λόγω σφάλματος στα επόμενα στάδια, ΔΕΝ ΔΙΑΓΡΑΦΗΚΑΝ:" -ForegroundColor Yellow
        Notify-Error "Εντοπίστηκαν σφάλματα. Τα ενδιάμεσα αρχεία διατηρήθηκαν."
        
        if ($mergedFile -and (Test-Path -LiteralPath $mergedFile)) {
            Write-Host "  [*] ΔΙΑΤΗΡΕΙΤΑΙ (Merged): $mergedFile" -ForegroundColor Green
        }
        if ($finalFiles) {
            foreach ($fn in $finalFiles) {
                if (Test-Path -LiteralPath $fn) {
                    Write-Host "  [*] ΔΙΑΤΗΡΕΙΤΑΙ (Final Cut): $fn" -ForegroundColor Green
                }
            }
        }

        if ($additionalTempFiles) {
            foreach ($fn in $additionalTempFiles) {
                if (Test-Path -LiteralPath $fn) {
                    Write-Host "  [*] ΔΙΑΤΗΡΕΙΤΑΙ (Temporary): $fn" -ForegroundColor Green
                }
            }
        }
        if ($fixedFiles) {
            foreach ($fx in $fixedFiles) {
                if (Test-Path -LiteralPath $fx) {
                    Write-Host "  [*] ΔΙΑΤΗΡΕΙΤΑΙ (Fixed): $fx" -ForegroundColor Green
                }
            }
        }
        Write-Host "--------------------------------------------------------" -ForegroundColor Red
        return
    }

    $ans = Read-Host "`nΌλα τα στάδια ολοκληρώθηκαν επιτυχώς! Θέλετε να διαγράψετε τα ενδιάμεσα προσωρινά αρχεία; (Y/N)"
    if ($ans -match '^[YyΝν]$') {
        Write-Host ""
        if ($fixedFiles) {
            foreach ($f in $fixedFiles) {
                if ($f -and (Test-Path -LiteralPath $f)) {
                    Remove-Item -LiteralPath $f -Force
                    Write-Host "[ΔΙΑΓΡΑΦΗΚΕ]: $f" -ForegroundColor Gray
                }
            }
        }
        if ($finalFiles -and $mergedFile -and (Test-Path -LiteralPath $mergedFile)) {
            foreach ($f in $finalFiles) {
                if ($f -and (Test-Path -LiteralPath $f)) {
                    Remove-Item -LiteralPath $f -Force
                    Write-Host "[ΔΙΑΓΡΑΦΗΚΕ]: $f" -ForegroundColor Gray
                }
            }
        }

        if ($additionalTempFiles) {
            foreach ($f in $additionalTempFiles) {
                if ($f -and (Test-Path -LiteralPath $f)) {
                    Remove-Item -LiteralPath $f -Force
                    Write-Host "[ΔΙΑΓΡΑΦΗΚΕ]: $f" -ForegroundColor Gray
                }
            }
        }

        if ($mergedFile -and $overlayFile -and (Test-Path -LiteralPath $overlayFile)) {
            if (Test-Path -LiteralPath $mergedFile) {
                Remove-Item -LiteralPath $mergedFile -Force
                Write-Host "[ΔΙΑΓΡΑΦΗΚΕ]: $mergedFile" -ForegroundColor Gray
            }
        }
    } else {
        Write-Host "[INFO] Όλα τα ενδιάμεσα αρχεία διατηρήθηκαν κατόπιν επιλογής χρήστη." -ForegroundColor Cyan
    }
}

# 1. Επιδιόρθωση (Lossless remuxing)
function Repair-Video ($inputFile) {
    $dir = Split-Path $inputFile -Parent
    $name = [System.IO.Path]::GetFileNameWithoutExtension($inputFile)
    $output = Join-Path $dir "$name`_fixed.mkv"
    Write-Host "`n>>> ΣΤΑΔΙΟ: Επιδιόρθωση αρχείου: $inputFile" -ForegroundColor Green
    
    $ffArgs = @("-y", "-i", $inputFile, "-c", "copy", $output)
    & "$script:ffmpegPath" @ffArgs

    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $output)) {
        Write-Host "`n[ΕΠΙΤΥΧΙΑ] Η επιδιόρθωση ολοκληρώθηκε: $output" -ForegroundColor Green
        Notify-Success "Η επιδιόρθωση βίντεο ολοκληρώθηκε."
        Start-Sleep -Seconds 2
        return $output
    }
    Notify-Error "Απέτυχε η επιδιόρθωση του αρχείου."
    Write-Host "`n[ΣΦΑΛΜΑ] Απέτυχε η επιδιόρθωση του $inputFile" -ForegroundColor Red
    Start-Sleep -Seconds 2
    return $null
}

# 2. Αφαίρεση Διαφημίσεων / Κοπή
function Cut-Video ($inputFile, $containerExt, $aspectChoice, $encodingOptions = $null, $crop43 = $false, $cutRange = $null) {
    Write-Host "`n>>> ΣΤΑΔΙΟ: Κοπή & Αφαίρεση Διαφημίσεων" -ForegroundColor Green
    if (-not $cutRange) { $cutRange = Read-CutRange }
    if (-not $encodingOptions) { $encodingOptions = Get-VideoEncodingOptions }
    
    if ([string]::IsNullOrWhiteSpace($containerExt)) {
        $containerInput = Read-Host "Επιλογή τύπου αρχείου (mkv ή mp4 - Πατήστε Enter για mkv)"
        $containerExt = if ($containerInput -match "mp4") { "mp4" } else { "mkv" }
    }

    if ([string]::IsNullOrWhiteSpace($aspectChoice)) {
        Write-Host "Επιλογή αναλογίας: 1. Default, 2. 16:9, 3. 4:3"
        $aspectChoice = Read-Host "Επέλεξε (1-3)"
    }

    $aspectParam = if ($aspectChoice -eq "2") { @("-aspect", "16:9") } elseif ($aspectChoice -eq "3") { @("-aspect", "4:3") } else { @() }

    $dir = Split-Path $inputFile -Parent
    $name = [System.IO.Path]::GetFileNameWithoutExtension($inputFile) -replace '_fixed$', ''
    $output = Join-Path $dir "$name`_final.$containerExt"

    Write-Host "`n>>> Εκτέλεση Κοπής..." -ForegroundColor Green
    
    $videoFilter = if ($crop43) { @("-vf", "crop=1440:1080:240:0") } else { @() }
    $ffArgs = @("-y", "-i", $inputFile, "-ss", $cutRange.Start, "-to", $cutRange.End) + $videoFilter + $encodingOptions + $aspectParam + @("-c:a", "aac", "-b:a", "192k", $output)
    & "$script:ffmpegPath" @ffArgs

    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $output)) {
        Write-Host "`n[ΕΠΙΤΥΧΙΑ] Η κοπή ολοκληρώθηκε: $output" -ForegroundColor Green
        Notify-Success "Η κοπή του βίντεο ολοκληρώθηκε."
        Start-Sleep -Seconds 2
        return $output
    }
    Notify-Error "Απέτυχε η κοπή του αρχείου."
    Write-Host "`n[ΣΦΑΛΜΑ] Απέτυχε η κοπή του αρχείου!" -ForegroundColor Red
    Start-Sleep -Seconds 2
    return $null
}

# 3. Συνένωση Αρχείων (Concat)
function Concat-Videos ($fileList, $outputDir, $containerExt, $outputName = $null) {
    if ($fileList.Count -lt 2) {
        if ($fileList.Count -eq 0) { return $null }
        Write-Host "Απαιτούνται τουλάχιστον 2 αρχεία για συνένωση." -ForegroundColor Yellow
        if ($outputName) {
            $singleOutput = Join-Path $outputDir $outputName
            if ([System.IO.Path]::GetFullPath($fileList[0]) -ne [System.IO.Path]::GetFullPath($singleOutput)) {
                Copy-Item -LiteralPath $fileList[0] -Destination $singleOutput -Force -ErrorAction Stop | Out-Null
                return $singleOutput
            }
        }
        return $fileList[0]
    }
    if ([string]::IsNullOrWhiteSpace($containerExt)) { $containerExt = "mkv" }

    $listFilePath = Join-Path $outputDir "concat_list.txt"
    $listContent = foreach ($f in $fileList) { "file '$($f -replace "'", "''")'" }
    Set-Content -LiteralPath $listFilePath -Value $listContent -Encoding utf8

    $mergedName = if ($outputName) { $outputName } else { "Merged_Final.$containerExt" }
    $mergedOutput = Join-Path $outputDir $mergedName
    Write-Host "`n>>> ΣΤΑΔΙΟ: Συνένωση αρχείων στο: $mergedOutput" -ForegroundColor Green
    
    $ffArgs = @("-y", "-f", "concat", "-safe", "0", "-i", $listFilePath, "-c", "copy", $mergedOutput)
    & "$script:ffmpegPath" @ffArgs

    if (Test-Path -LiteralPath $listFilePath) { Remove-Item -LiteralPath $listFilePath -Force }

    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $mergedOutput)) {
        Write-Host "`n[ΕΠΙΤΥΧΙΑ] Η συνένωση ολοκληρώθηκε: $mergedOutput" -ForegroundColor Green
        Notify-Success "Η συνένωση αρχείων ολοκληρώθηκε."
        Start-Sleep -Seconds 2
        return $mergedOutput
    }
    Notify-Error "Απέτυχε η συνένωση αρχείων."
    Write-Host "`n[ΣΦΑΛΜΑ] Απέτυχε η συνένωση των αρχείων!" -ForegroundColor Red
    Start-Sleep -Seconds 2
    return $null
}

# 4. Επικάλυψη Logo & Banner (Με Δυναμική Υποστήριξη Διαφορετικού Logo ανά Διάστημα)
# 4. Επικάλυψη Logo & Banner (Οριστική Διόρθωση με Case-Insensitive Dictionary)
function Apply-OverlayBanner ($inputFile, $outputDir, $encodingOptions = $null, $segments = $null) {
    Write-Host "`n>>> ΣΤΑΔΙΟ: Επικάλυψη Logo & Banner" -ForegroundColor Green
    if (-not $encodingOptions) { $encodingOptions = Get-VideoEncodingOptions }
    $segmentBatch = $segments -and $segments.Count -gt 0
    if ($segmentBatch) { $inputFile = $segments[0].File }
    Write-Host "`n-- Επιλογή τύπου επικάλυψης --" -ForegroundColor Yellow
    Write-Host " 1. Μόνο Logo (Εφαρμογή των προγραμματισμένων schedules)"
    Write-Host " 2. Logo Schedules + Banner Τίτλου (Λευκό πλαίσιο με κείμενα)"
    $subChoice = Read-Host "Επιλέξτε (1 ή 2)"

    if ([string]::IsNullOrWhiteSpace($outputDir)) { $outputDir = Split-Path $inputFile -Parent }
    $output = Join-Path $outputDir "Merged_Final_noSign.mkv"
    $previewImage = Join-Path $outputDir "preview.jpg"
    $rawPreviewImage = Join-Path $outputDir "preview_raw.jpg"
    $sourceInputArgs = [System.Collections.Generic.List[string]]::new()
    $sourceFilterParts = [System.Collections.Generic.List[string]]::new()
    $sourceCount = if ($segmentBatch) { $segments.Count } else { 1 }
    $sourceFilter = ""
    if ($segmentBatch) {
        $videoLabels = [System.Collections.Generic.List[string]]::new()
        $audioLabels = [System.Collections.Generic.List[string]]::new()
        for ($i = 0; $i -lt $segments.Count; $i++) {
            $segment = $segments[$i]
            $sourceInputArgs.Add("-i")
            $sourceInputArgs.Add($segment.File)
            $start = ([double]$segment.StartSeconds).ToString("0.###", [System.Globalization.CultureInfo]::InvariantCulture)
            $end = ([double]$segment.EndSeconds).ToString("0.###", [System.Globalization.CultureInfo]::InvariantCulture)
            $videoLabel = "trimmed_v$i"
            $audioLabel = "trimmed_a$i"
            $sourceFilterParts.Add("[${i}:v]trim=start=${start}:end=${end},setpts=PTS-STARTPTS[$videoLabel]")
            $sourceFilterParts.Add("[${i}:a]atrim=start=${start}:end=${end},asetpts=PTS-STARTPTS[$audioLabel]")
            $videoLabels.Add("[$videoLabel]")
            $audioLabels.Add("[$audioLabel]")
        }
        $sourceFilterParts.Add("$($videoLabels -join '')concat=n=$($segments.Count):v=1:a=0[basev]")
        $sourceFilterParts.Add("$($audioLabels -join '')concat=n=$($segments.Count):v=0:a=1[basea]")
        $sourceFilter = $sourceFilterParts -join ";"
    } else {
        $sourceInputArgs.Add("-i")
        $sourceInputArgs.Add($inputFile)
    }

    $seasonText = " "
    $epTitle = " "
    $seasonFilePath = Join-Path $scriptDir "season_text.txt"
    $textFilePath = Join-Path $scriptDir "ep_text.txt"

    if ($subChoice -eq "2") {
        $seasonText = Read-Host "`nΕισάγετε κείμενο κύκλου (δηλαδή 2ος ΚΥΚΛΟΣ - Ε19)"
        if ([string]::IsNullOrWhiteSpace($seasonText)) { $seasonText = " " }
        [System.IO.File]::WriteAllText($seasonFilePath, $seasonText, (New-Object System.Text.UTF8Encoding $false))

        $epTitle = Read-Host "Εισάγετε τίτλο επεισοδίου (δηλαδή House vs. God)"
        if ([string]::IsNullOrWhiteSpace($epTitle)) { $epTitle = " " }
        [System.IO.File]::WriteAllText($textFilePath, $epTitle, (New-Object System.Text.UTF8Encoding $false))
    }

    $previewLoop = $true
    while ($previewLoop) {
        # Επαναϋπολογισμός έγκυρων schedules σε κάθε επανάληψη Preview
        $validSchedules = [System.Collections.Generic.List[object]]::new()
        if ($script:logoSchedules) {
            foreach ($sched in $script:logoSchedules) {
                if ($sched -and -not [string]::IsNullOrWhiteSpace($sched.File) -and (Test-Path -LiteralPath $sched.File)) {
                    $validSchedules.Add($sched)
                }
            }
        }

        if ($validSchedules.Count -eq 0) {
            Write-Host "`n[INFO] Δεν βρέθηκαν έγκυρα αρχεία logo στα Schedules. Παρακαλώ επιλέξτε ένα εξ' ορισμού logo:" -ForegroundColor Yellow
            $defaultLogo = Select-LogoFile
            if (-not $defaultLogo) { return $null }
            $defaultEntry = @{ File = $defaultLogo; Start = "00:00:00.000"; Duration = "99:59:59.000"; FadeIn = "0"; FadeOut = "0" }
            $validSchedules.Add($defaultEntry)
            $script:logoSchedules = @($defaultEntry)
        }

		# --- ΕΝΑΡΞΗ PREVIEW ---
        $script:IsRunningPreview = $true
        # ---------------------
		
        $fadeOutSec = Convert-TimeToSeconds $script:logoFadeOut
		
		$previewSec = Convert-TimeToSeconds $script:previewTime
        if ($segmentBatch) {
            $totalDuration = 0.0
            foreach ($segment in $segments) {
                $totalDuration += [double]$segment.EndSeconds - [double]$segment.StartSeconds
            }
            if ($totalDuration -gt 0 -and $previewSec -ge $totalDuration) {
                $previewSec = [math]::Max(0, $totalDuration - 0.1)
            }
        }

        $posCoords = $script:logoPosition.Split(':')
        $logoX = $posCoords[0]
        $logoY = $posCoords[1]
        $lWidth = [int]$script:logoWidth
        $logoAlpha = ([double]$script:logoOpacity / 100.0).ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture)

        $bannerCoords = $script:bannerPosition.Split(':')
        $bannerX = $bannerCoords[0]
        $bannerY = $bannerCoords[1]
        $bWidth  = [int]$script:bannerWidth
        $bHeight = [math]::Round($bWidth / 4.4)
        $script:bannerHeight = $bHeight.ToString()
        $bannerAlpha = ([double]$script:bannerOpacity / 100.0).ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture)

        $scaleFactor = $bWidth / 220.0
        $fontSize1   = [math]::Round(22 * $scaleFactor)
        $fontSize2   = [math]::Round(20 * $scaleFactor)
        $textX       = [math]::Round(12 * $scaleFactor)
        $textY1      = [math]::Round(6 * ($bHeight / 50.0))
        $textY2      = [math]::Round(28 * ($bHeight / 50.0))

        $logoInputArgs = [System.Collections.Generic.List[string]]::new()
        $filterParts = [System.Collections.Generic.List[string]]::new()
        $finalFilterParts = [System.Collections.Generic.List[string]]::new()
        $previewCurrentVideoInput = "0:v"
        $currentVideoInput = if ($segmentBatch) { "basev" } else { "0:v" }
        
        $schedCount = $validSchedules.Count

        # Χρήση Case-Insensitive Dictionary για απόλυτη ασφάλεια στις διαδρομές αρχείων
        $fileToIndex = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::OrdinalIgnoreCase)
        $previewFileToIndex = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::OrdinalIgnoreCase)
        $inputIdx = $sourceCount
        $previewInputIdx = 1

        foreach ($sched in $validSchedules) {
            $resolvedPath = (Get-Item -LiteralPath $sched.File).FullName
            if (-not $fileToIndex.ContainsKey($resolvedPath)) {
                $fileToIndex[$resolvedPath] = $inputIdx
                $previewFileToIndex[$resolvedPath] = $previewInputIdx

                $isImg = $resolvedPath -match '\.(jpg|jpeg|png)$'
                if ($isImg) {
                    $logoInputArgs.Add("-loop")
                    $logoInputArgs.Add("1")
                } else {
                    $logoInputArgs.Add("-stream_loop")
                    $logoInputArgs.Add("-1")
                }
                $logoInputArgs.Add("-i")
                $logoInputArgs.Add($resolvedPath)

                $inputIdx++
                $previewInputIdx++
            }
        }

        for ($i = 0; $i -lt $schedCount; $i++) {
            $sched = $validSchedules[$i]
            $resolvedPath = (Get-Item -LiteralPath $sched.File).FullName
            
            $fileIdx = [int]$fileToIndex[$resolvedPath]
            $previewFileIdx = [int]$previewFileToIndex[$resolvedPath]

            if (-not $fileIdx -or $fileIdx -lt 1) {
                Write-Host "[ΣΦΑΛΜΑ] Μη έγκυρος δείκτης εισόδου για το αρχείο: $resolvedPath" -ForegroundColor Red
                return $null
            }

            $startTimeSec = Convert-TimeToSeconds $sched.Start
            $durSec       = Convert-TimeToSeconds $sched.Duration
            $fadeInSec    = [double]$sched.FadeIn
            $fadeOutLogoSec = [double]$sched.FadeOut
            
            $enableExpr = "between(t + $previewSec,$startTimeSec,$($startTimeSec + $durSec))"

			$fadeFilter = ""
			if ($fadeInSec -gt 0) {
				$fadeFilter = ",fade=t=in:st=" + $startTimeSec + ":d=" + $fadeInSec + ":alpha=1"
			}
			if ($fadeOutLogoSec -gt 0) {
				$fadeOutStart = $startTimeSec + $durSec - $fadeOutLogoSec
				if ($fadeOutStart -ge $startTimeSec) {
					$fadeFilter += ",fade=t=out:st=" + $fadeOutStart + ":d=" + $fadeOutLogoSec + ":alpha=1"
				}
			}

            $finalFadeFilter = $fadeFilter
            if ($script:IsRunningPreview) {
                $fadeFilter = ""
            }

			$pipName = "pip$i"
			$isLastLogo = ($i -eq $schedCount - 1)
			if ($isLastLogo -and $subChoice -eq "1") {
				$nextVideoInput = "final"
			} else {
				$nextVideoInput = "v_logo_$i"
			}

            $filterPart = "[${previewFileIdx}:v]scale=${lWidth}:-1,format=yuva420p,colorchannelmixer=aa=$logoAlpha${fadeFilter}[$pipName];[$previewCurrentVideoInput][$pipName]overlay=x=$logoX`:y=$logoY`:enable='$enableExpr':shortest=1[$nextVideoInput]"
            $finalFilterPart = "[${fileIdx}:v]scale=${lWidth}:-1,format=yuva420p,colorchannelmixer=aa=$logoAlpha${finalFadeFilter}[$pipName];[$currentVideoInput][$pipName]overlay=x=$logoX`:y=$logoY`:enable='$enableExpr':shortest=1[$nextVideoInput]"
            $filterParts.Add($filterPart)
            $finalFilterParts.Add($finalFilterPart)

            $previewCurrentVideoInput = $nextVideoInput
			$currentVideoInput = $nextVideoInput
        }
		
		
        if ($subChoice -eq "2") {
            $escapedSeasonPath = ($seasonFilePath -replace '\\', '/').Replace(':', '\:')
            $escapedEpPath = ($textFilePath -replace '\\', '/').Replace(':', '\:')
            $bannerFinalInput = "final"

            $bannerBaseFilters = @(
                "color=c=white@${bannerAlpha}:s=${bWidth}x${bHeight}[box]",
                "[box]drawtext=fontfile='C\:/Windows/Fonts/arialbd.ttf':textfile='$escapedSeasonPath':x=$textX`:y=$textY1`:fontsize=$fontSize1`:fontcolor=black[tb1]",
                "[tb1]drawtext=fontfile='C\:/Windows/Fonts/arialbd.ttf':textfile='$escapedEpPath':x=$textX`:y=$textY2`:fontsize=$fontSize2`:fontcolor=black[tb2]"
            )
            foreach ($bf in $bannerBaseFilters) {
                $filterParts.Add($bf)
                $finalFilterParts.Add($bf)
            }

            $filterParts.Add("[tb2]format=yuva420p[banner]")
            $filterParts.Add("[$previewCurrentVideoInput][banner]overlay=x=$bannerX`:y=$bannerY`:shortest=1[$bannerFinalInput]")
            $finalFilterParts.Add("[tb2]format=yuva420p,fade=t=out:st=$fadeOutSec`:d=1:alpha=1[banner]")
            $finalFilterParts.Add("[$currentVideoInput][banner]overlay=x=$bannerX`:y=$bannerY`:shortest=1[$bannerFinalInput]")
        }

        $filter = $filterParts -join ";"

        Write-Host "`n>>> Δημιουργία εικόνας προεπισκόπησης (Preview JPG στο $script:previewTime)..." -ForegroundColor Cyan
        
        # [ΑΦΑΙΡΕΘΗΚΕ ΕΔΩ] Ο υπολογισμός δεν χρειάζεται να ξαναγίνει εδώ, υπάρχει ήδη πιο πάνω!
		# $previewSec = Convert-TimeToSeconds $script:previewTime
		
		
		# 1. Βήμα 1: Αστραπιαία εξαγωγή του καθαρού καρέ βίντεο με Fast Seek
		Write-Host "`n>>> Δημιουργία καθαρού καρέ προεπισκόπησης (Fast Seek στο $script:previewTime)..." -ForegroundColor Cyan

        $previewSource = $inputFile
        $previewSeek = $script:previewTime
        if ($segmentBatch) {
            $timelineOffset = 0.0
            $previewFound = $false
            foreach ($segment in $segments) {
                $segmentDuration = [double]$segment.EndSeconds - [double]$segment.StartSeconds
                if ($previewSec -lt ($timelineOffset + $segmentDuration)) {
                    $previewSource = $segment.File
                    $localPreviewTime = [math]::Max(0, $previewSec - $timelineOffset)
                    $sourcePreviewTime = [double]$segment.StartSeconds + $localPreviewTime
                    $previewSeek = $sourcePreviewTime.ToString("0.###", [System.Globalization.CultureInfo]::InvariantCulture)
                    $previewFound = $true
                    break
                }
                $timelineOffset += $segmentDuration
            }
            if (-not $previewFound) {
                $lastSegment = $segments[$segments.Count - 1]
                $previewSource = $lastSegment.File
                $lastDuration = [double]$lastSegment.EndSeconds - [double]$lastSegment.StartSeconds
                $sourcePreviewTime = [double]$lastSegment.StartSeconds + [math]::Max(0, $lastDuration - 0.1)
                $previewSeek = $sourcePreviewTime.ToString("0.###", [System.Globalization.CultureInfo]::InvariantCulture)
            }
        }

		$rawPreviewArgs = @(
			"-hide_banner", "-loglevel", "error", "-y",
			"-ss", $previewSeek,
			"-i", $previewSource,
			"-vframes", "1",
			"-q:v", "2",
			$rawPreviewImage
		)
		& "$script:ffmpegPath" @rawPreviewArgs

        if (Test-Path -LiteralPath $rawPreviewImage) {
            # 2. Βήμα 2: Εφαρμογή των φίλτρων overlay πάνω στο απομονωμένο καρέ
            Write-Host "`n>>> Εφαρμογή λογότυπου στην εικόνα προεπισκόπησης..." -ForegroundColor Cyan

            $overlayPreviewArgs = @(
                "-hide_banner", "-loglevel", "error", "-y",
                "-i", $rawPreviewImage
            ) + @($logoInputArgs) + @(
                "-filter_complex", $filter,
                "-map", "[final]",
                "-vframes", "1",
                "-q:v", "2",
                $previewImage
            )
            & "$script:ffmpegPath" @overlayPreviewArgs

            if (Test-Path -LiteralPath $rawPreviewImage) { Remove-Item -LiteralPath $rawPreviewImage -Force }
        }

        if (Test-Path -LiteralPath $previewImage) {
            Write-Host "`n[INFO] Άνοιγμα εικόνας προεπισκόπησης: $previewImage" -ForegroundColor Green
            Invoke-Item -LiteralPath $previewImage
            
            $confirm = Read-Host "`nΕγκρίνετε το αποτέλεσμα της προεπισκόπησης για έναρξη κωδικοποίησης; (Y: Έναρξη / N: Διορθώσεις / Q: Ακύρωση)"
            if ($confirm -match '^[YyΝν]$') {
				# --- ΤΕΛΟΣ PREVIEW (Ξεκινάει η κανονική κωδικοποίηση) ---
                $script:IsRunningPreview = $false

                $previewLoop = $false
            }
            elseif ($confirm -match '^[Qq]$') {
                Write-Host "[ΑΚΥΡΩΣΗ] Η διαδικασία κωδικοποίησης ακυρώθηκε από τον χρήστη." -ForegroundColor Yellow
                if (Test-Path -LiteralPath $previewImage) { Remove-Item -LiteralPath $previewImage -Force }
                return $null
            }
            else {
                $inSubMenu = $true
                while ($inSubMenu) {
                    Write-Host "`n========================================================" -ForegroundColor Yellow
                    Write-Host "             ΥΠΟΜΕΝΟΥ ΔΙOΡΘΩΣΕΩΝ PREVIEW                " -ForegroundColor Yellow
                    Write-Host "========================================================" -ForegroundColor Yellow
                    Write-Host " 1. Αλλαγή Χρόνου Preview          [Τρέχων: $script:previewTime]"
                    Write-Host " 2. [LOGO] Θέση & Πλάτος           [Θέση: $script:logoPosition | W: $script:logoWidth px]"
                    Write-Host " 3. [BANNER] Θέση & Πλάτος         [Θέση: $script:bannerPosition | W: $script:bannerWidth px]"
                    Write-Host " 4. [LOGO] Διαχείριση Schedules    [Σύνολο: $($script:logoSchedules.Count) διαστήματα]"
                    Write-Host " 5. [BANNER] Χρόνος Fade-Out       [$script:logoFadeOut]"
                    if ($subChoice -eq "2") {
                        Write-Host " 6. Διόρθωση Κειμένων Banner       [Κύκλος: $seasonText | Τίτλος: $epTitle]"
                    }
                    Write-Host " R. Δημιουργία Νέου Preview (Επανέλεγχος)" -ForegroundColor Green
                    Write-Host " Q. Ακύρωση Διαδικασίας" -ForegroundColor Red
                    Write-Host "========================================================" -ForegroundColor Yellow
                    
                    $modChoice = Read-Host "Επιλέξτε ρύθμιση για αλλαγή (1-6, R για νέο preview, Q για ακύρωση)"
                    
                    switch ($modChoice) {
                        "1" { Set-PreviewTime }
                        "2" {
                            Set-LogoPosition
                            Set-LogoWidth
                        }
                        "3" {
                            Set-BannerPosition
                            Set-BannerWidth
                        }
                        "4" { Set-LogoSchedules }
                        "5" { Set-LogoFadeOut }
                        "6" {
                            if ($subChoice -eq "2") {
                                $newSeason = Read-Host "Νέο κείμενο κύκλου (Enter για διατήρηση: $seasonText)"
                                if (-not [string]::IsNullOrWhiteSpace($newSeason)) {
                                    $seasonText = $newSeason
                                    [System.IO.File]::WriteAllText($seasonFilePath, $seasonText, (New-Object System.Text.UTF8Encoding $false))
                                }

                                $newTitle = Read-Host "Νέος τίτλος επεισοδίου (Enter για διατήρηση: $epTitle)"
                                if (-not [string]::IsNullOrWhiteSpace($newTitle)) {
                                    $epTitle = $newTitle
                                    [System.IO.File]::WriteAllText($textFilePath, $epTitle, (New-Object System.Text.UTF8Encoding $false))
                                }
                            }
                        }
                        "r" { $inSubMenu = $false }
                        "R" { $inSubMenu = $false }
                        "q" {
                            Write-Host "[ΑΚΥΡΩΣΗ] Η διαδικασία ακυρώθηκε από τον χρήστη." -ForegroundColor Yellow
                            if (Test-Path -LiteralPath $previewImage) { Remove-Item -LiteralPath $previewImage -Force }
                            return $null
                        }
                        "Q" {
                            Write-Host "[ΑΚΥΡΩΣΗ] Η διαδικασία ακυρώθηκε από τον χρήστη." -ForegroundColor Yellow
                            if (Test-Path -LiteralPath $previewImage) { Remove-Item -LiteralPath $previewImage -Force }
                            return $null
                        }
                        default { Write-Host "Μη έγκυρη επιλογή." -ForegroundColor Red }
                    }
                }
            }
        } else {
            Write-Host "[ΠΡΟΕΙΔOΠΟΙΗΣΗ] Απέτυχε η δημιουργία εικόνας προεπισκόπησης. Συνέχεια με κωδικοποίηση..." -ForegroundColor Yellow
            $previewLoop = $false
        }
    }

    Write-Host "`n>>> Επεξεργασία σε εξέλιξη (Εφαρμογή Overlay)... Παρακαλώ περιμένετε." -ForegroundColor Cyan

    $filter = $finalFilterParts -join ";"
    
    # --- ΔΙΟΡΘΩΣΗ ΧΡΟΝΙΣΜΟΥ LOGO SCHEDULE ---
    # Το Preview χρησιμοποιεί στατικό καρέ, άρα το φίλτρο του χρειάζεται
    # μετατόπιση με Preview Time. Στην τελική κωδικοποίηση, το t είναι ήδη
    # ο χρόνος του αρχικού βίντεο. Αφαιρούμε τη μετατόπιση πάντα, ακόμη κι
    # αν το Preview απέτυχε ή παρακάμφθηκε.
    $filter = $filter -replace 'between[(]t [+] [^,]+,', 'between(t,'
    # ------------------------------------------

    if ($segmentBatch) {
        $filter = "$sourceFilter;$filter"
        $ffArgs = @("-y") + @($sourceInputArgs) + @($logoInputArgs) + @("-filter_complex", $filter, "-map", "[final]", "-map", "[basea]") + $encodingOptions + @("-c:a", "aac", "-b:a", "192k", $output)
    } else {
        $ffArgs = @("-y") + @($sourceInputArgs) + @($logoInputArgs) + @("-filter_complex", $filter, "-map", "[final]", "-map", "0:a") + $encodingOptions + @("-c:a", "copy", $output)
    }
    & "$script:ffmpegPath" @ffArgs

    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $output)) {
        if (Test-Path -LiteralPath $previewImage) { Remove-Item -LiteralPath $previewImage -Force }
        Write-Host "`n========================================================" -ForegroundColor Green
        Write-Host " [ΕΠΙΤΥΧΙΑ] Η εφαρμογή Overlay ολοκληρώθηκε!" -ForegroundColor Green
        Write-Host " Αρχείο: $output" -ForegroundColor Gray
        Write-Host "========================================================" -ForegroundColor Green
        
        Notify-Success "Η εφαρμογή Overlay ολοκληρώθηκε επιτυχώς!"
        Start-Sleep -Seconds 2
        return $output
    }

    Write-Host "`n========================================================" -ForegroundColor Red
    Write-Host " [ΣΦΑΛΜΑ] Η διαδικασία Apply-OverlayBanner απέτυχε!" -ForegroundColor Red
    Write-Host "========================================================" -ForegroundColor Red
    Notify-Error "Απέτυχε η διαδικασία Apply-OverlayBanner."
    Start-Sleep -Seconds 2
    return $null
}

# 5. Διπλός Ήχος / Stereo Dialog Boost
function Apply-AudioBooster ($inputFile, $outputDir) {
    if ([string]::IsNullOrWhiteSpace($outputDir)) { $outputDir = Split-Path $inputFile -Parent }
    $name = [System.IO.Path]::GetFileNameWithoutExtension($inputFile)
    $output = Join-Path $outputDir "$name - double audio.mkv"

    $channelsRaw = & "$script:ffprobePath" -v error -select_streams a:0 -show_entries stream=channels -of default=noprint_wrappers=1:nokey=1 "$inputFile" | Select-Object -First 1
    $channelCount = 0
    if (-not [int]::TryParse("$channelsRaw".Trim(), [ref]$channelCount) -or $channelCount -le 0) {
        Notify-Error "Δεν βρέθηκε έγκυρο κανάλι ήχου στο αρχείο."
        Write-Host "`n[ΣΦΑΛΜΑ] Δεν εντοπίστηκε έγκυρο stream ήχου στο αρχείο: $inputFile" -ForegroundColor Red
        Start-Sleep -Seconds 2
        return $null
    }

    $CompandFilter = "compand=attacks=0.02:decays=0.2:points=-60/-60|-40/-34|-20/-20|0/-10"
    $LimiterFilter = "alimiter=level_in=1:level_out=1:limit=0.89:attack=5:release=50:asc=1"

    if ($channelCount -ge 6) {
        $AudioFilter = "[0:a]pan=stereo|c0=0.5*L+0.8*C+0.3*SR|c1=0.5*R+0.8*C+0.3*SL,$CompandFilter,dynaudnorm=f=150:g=15,$LimiterFilter[norma]"
    } else {
        $AudioFilter = "[0:a]highpass=f=200,equalizer=f=2000:width_type=h:width=1000:g=6,$CompandFilter,dynaudnorm=f=150:g=15,$LimiterFilter[norma]"
    }

    Write-Host "`n>>> ΣΤΑΔΙO: Επεξεργασία Ήχου & Δημιουργία Δεύτερου Καναλιού..." -ForegroundColor Green
    
    $ffArgs = @("-y", "-i", $inputFile, "-filter_complex", $AudioFilter, "-map", "0:v", "-c:v", "copy", "-map", "0:a", "-c:a:0", "copy", "-map", "[norma]", "-c:a:1", "aac", "-b:a:1", "192k", "-metadata:s:a:0", "title=Original Audio", "-metadata:s:a:1", "title=Stereo Dialog Boost (Limited)", $output)
    & "$script:ffmpegPath" @ffArgs

    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $output)) {
        Write-Host "`n[ΕΠΙΤΥΧΙΑ] Η επεξεργασία ήχου ολοκληρώθηκε: $output" -ForegroundColor Green
        Notify-Success "Η ενίσχυση ήχου ολοκληρώθηκε."
        Start-Sleep -Seconds 2
        return $output
    }
    Notify-Error "Απέτυχε η επεξεργασία ήχου."
    Write-Host "`n[ΣΦΑΛΜΑ] Απέτυχε η επεξεργασία ήχου!" -ForegroundColor Red
    Start-Sleep -Seconds 2
    return $null
}

# 6. Μετατροπή Crop 16:9 σε 4:3 (Περικοπή μαύρων μπαρών)
function Convert-Crop43 ($inputFile, $outputDir, $encodingOptions = $null) {
    if ([string]::IsNullOrWhiteSpace($outputDir)) { $outputDir = Split-Path $inputFile -Parent }
    if (-not $encodingOptions) { $encodingOptions = Get-VideoEncodingOptions }
    $output = Join-Path $outputDir "Output_43_Cleaned.mkv"
    Write-Host "`n>>> ΣΤΑΔΙO: Μετατροπή Aspect Ratio (Crop 1440x1080 σε 4:3) στο: $output" -ForegroundColor Green
    
    $ffArgs = @("-y", "-i", $inputFile, "-vf", "crop=1440:1080:240:0") + $encodingOptions + @("-c:a", "copy", $output)
    & "$script:ffmpegPath" @ffArgs

    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $output)) {
        Write-Host "`n[ΕΠΙΤΥΧΙΑ] Το Crop 4:3 ολοκληρώθηκε: $output" -ForegroundColor Green
        Notify-Success "Το Crop 4:3 ολοκληρώθηκε επιτυχώς."
        Start-Sleep -Seconds 2
        return $output
    }
    Notify-Error "Απέτυχε το Crop 4:3."
    Write-Host "`n[ΣΦΑΛΜΑ] Απέτυχε το Crop 4:3!" -ForegroundColor Red
    Start-Sleep -Seconds 2
    return $null
}

# --- ΒΟΗΘΗΤΙΚΕΣ ΣΥΝΑΡΤΗΣΕΙΣ BATCH PIPELINES ---
function Invoke-BatchRepair ($files) {
    $repairedList = [System.Collections.Generic.List[object]]::new()
    $total = $files.Count
    Write-Host "`n========================================================" -ForegroundColor Cyan
    Write-Host "   ΦΑΣΗ 1/3: ΕΠΙΔΙΟΡΘΩΣΗ ΑΡΧΕΙΩΝ ($total αρχεία)" -ForegroundColor Cyan
    Write-Host "========================================================" -ForegroundColor Cyan
    for ($i = 0; $i -lt $total; $i++) {
        $origFile = $files[$i]
        Write-Host "`n[$($i + 1)/$total] Επιδιόρθωση: $([System.IO.Path]::GetFileName($origFile))" -ForegroundColor Yellow
        $repaired = Repair-Video $origFile
        if ($repaired) {
            $repairedList.Add(@{
                OriginalFile = $origFile
                RepairedFile = $repaired
            })
        }
    }
    return ,$repairedList
}

function Read-BatchCutRanges ($repairedList) {
    $cutItems = [System.Collections.Generic.List[object]]::new()
    $total = $repairedList.Count
    Write-Host "`n========================================================" -ForegroundColor Cyan
    Write-Host "   ΦΑΣΗ 2/3: ΚΑΤΑΧΩΡΗΣΗ ΧΡΟΝΩΝ ΑΠΟΚΟΠΗΣ ($total αρχεία)" -ForegroundColor Cyan
    Write-Host "========================================================" -ForegroundColor Cyan
    for ($i = 0; $i -lt $total; $i++) {
        $item = $repairedList[$i]
        $displayName = [System.IO.Path]::GetFileName($item.OriginalFile)
        $cutRange = Read-CutRange "[$($i + 1)/$total] $displayName"
        $cutItems.Add(@{
            OriginalFile = $item.OriginalFile
            RepairedFile = $item.RepairedFile
            CutRange     = $cutRange
        })
    }
    return ,$cutItems
}

function Show-ConcatenatedTimeline ($segments) {
    Write-Host "`n========================================================" -ForegroundColor Cyan
    Write-Host "        ΧΡΟΝΟΔΙΑΓΡΑΜΜΑ ΣΥΝΕΝΩΜΕΝΟΥ ΒΙΝΤΕΟ (TIMELINE)     " -ForegroundColor Cyan
    Write-Host "========================================================" -ForegroundColor Cyan
    $offset = 0.0
    for ($i = 0; $i -lt $segments.Count; $i++) {
        $seg = $segments[$i]
        $dur = [double]$seg.EndSeconds - [double]$seg.StartSeconds
        $name = if ($seg.OriginalFile) { [System.IO.Path]::GetFileName($seg.OriginalFile) } else { [System.IO.Path]::GetFileName($seg.File) }
        $segRangeStr = "$(Convert-SecondsToTime $seg.StartSeconds) -> $(Convert-SecondsToTime $seg.EndSeconds)"
        $mergedRangeStr = "$(Convert-SecondsToTime $offset) -> $(Convert-SecondsToTime ($offset + $dur))"
        $durStr = Convert-SecondsToTime $dur
        Write-Host (" [{0}] {1}" -f ($i + 1), $name) -ForegroundColor Yellow
        Write-Host ("     Αποκοπή τμήματος:  {0} (Διάρκεια: {1})" -f $segRangeStr, $durStr) -ForegroundColor Gray
        Write-Host ("     Στο συνενωμένο:    {0}" -f $mergedRangeStr) -ForegroundColor Green
        $offset += $dur
    }
    Write-Host "--------------------------------------------------------" -ForegroundColor Cyan
    Write-Host (" Συνολική διάρκεια συνενωμένου βίντεο: {0}" -f (Convert-SecondsToTime $offset)) -ForegroundColor Cyan
    Write-Host "========================================================" -ForegroundColor Cyan
}

function Read-SegmentLogoSchedules ($segments) {
    $totalMergedDuration = 0.0
    foreach ($s in $segments) {
        $totalMergedDuration += ([double]$s.EndSeconds - [double]$s.StartSeconds)
    }
    $totalMergedFmt = Convert-SecondsToTime $totalMergedDuration

    Write-Host "`n-- Επιλογή τρόπου προγραμματισμού Logo (Schedules) --" -ForegroundColor Yellow
    Write-Host " 1. Ενιαίο logo σε όλη τη διάρκεια του συνενωμένου βίντεο (00:00:00.000 -> $totalMergedFmt)"
    Write-Host " 2. Schedules ανά τμήμα (με αυτόματο επανυπολογισμό στο συνενωμένο βίντεο)"
    Write-Host " 3. Και τα δύο (ενιαίο logo σε όλη τη διάρκεια + επιπλέον schedules ανά τμήμα)"
    Write-Host " Enter. Χρήση των αποθηκευμένων Schedules ($($script:logoSchedules.Count) διαστήματα)"
    $schedMode = Read-Host "Επιλέξτε (1, 2, 3 ή Enter)"
    if ($schedMode -notin @("1", "2", "3")) { return }

    $recalculated = [System.Collections.Generic.List[object]]::new()

    if ($schedMode -eq "1" -or $schedMode -eq "3") {
        Write-Host "`n--- Ενιαίο Logo για όλη τη διάρκεια ($totalMergedFmt) ---" -ForegroundColor Cyan
        $fullLogo = Select-LogoFile
        if ($fullLogo) {
            $fullFadeI = Read-Host "Διάρκεια Fade-In στην αρχή σε δευτερόλεπτα (Enter για 0)"
            $fullFadeO = Read-Host "Διάρκεια Fade-Out στο τέλος σε δευτερόλεπτα (Enter για 0)"
            if ([string]::IsNullOrWhiteSpace($fullFadeI) -or ($fullFadeI -notmatch '^\d+(\.\d+)?$')) { $fullFadeI = "0" }
            if ([string]::IsNullOrWhiteSpace($fullFadeO) -or ($fullFadeO -notmatch '^\d+(\.\d+)?$')) { $fullFadeO = "0" }

            $recalculated.Add(@{
                File     = $fullLogo
                Start    = "00:00:00.000"
                Duration = $totalMergedFmt
                FadeIn   = $fullFadeI
                FadeOut  = $fullFadeO
            })
            Write-Host ("[ΠΡΟΣΤΕΘΗΚΕ] Ενιαίο Logo -> Έναρξη: 00:00:00.000 | Διάρκεια: {0} | Fade-In: {1}s | Fade-Out: {2}s" -f $totalMergedFmt, $fullFadeI, $fullFadeO) -ForegroundColor Green
        }
    }

    if ($schedMode -eq "2" -or $schedMode -eq "3") {
        $timelineOffset = 0.0
        $timePattern = '^(?:\d+(?:\.\d+)?|\d+:\d+(?:\.\d+)?|\d+:\d+:\d+(?:\.\d+)?)$'

        for ($i = 0; $i -lt $segments.Count; $i++) {
            $seg = $segments[$i]
            $segDur = [double]$seg.EndSeconds - [double]$seg.StartSeconds
            $segName = if ($seg.OriginalFile) { [System.IO.Path]::GetFileName($seg.OriginalFile) } else { [System.IO.Path]::GetFileName($seg.File) }
        $segStartFmt = Convert-SecondsToTime $seg.StartSeconds
        $segEndFmt = Convert-SecondsToTime $seg.EndSeconds
        $mergedStartFmt = Convert-SecondsToTime $timelineOffset
        $mergedEndFmt = Convert-SecondsToTime ($timelineOffset + $segDur)

        Write-Host "`n--------------------------------------------------------" -ForegroundColor Yellow
        Write-Host (" ΤΜΗΜΑ [{0}/{1}]: {2}" -f ($i + 1), $segments.Count, $segName) -ForegroundColor Yellow
        Write-Host (" Εύρος στο επιδιορθωμένο αρχείο: {0} -> {1}" -f $segStartFmt, $segEndFmt) -ForegroundColor Gray
        Write-Host (" Θέση στο συνενωμένο βίντεο:   {0} -> {1}" -f $mergedStartFmt, $mergedEndFmt) -ForegroundColor Cyan
        Write-Host "--------------------------------------------------------" -ForegroundColor Yellow

        $addForSeg = Read-Host "Προσθήκη schedule logo για το τμήμα $($i + 1); (Y/N, προεπιλογή Y)"
        $wantsMore = [string]::IsNullOrWhiteSpace($addForSeg) -or ($addForSeg -match '^[YyΝν]$')

        while ($wantsMore) {
            $chosenLogo = Select-LogoFile
            if (-not $chosenLogo) { break }

            while ($true) {
                $rawStart = Read-Host "Χρόνος έναρξης στο επιδιορθωμένο τμήμα ($segStartFmt - $segEndFmt, Enter για $segStartFmt)"
                if ([string]::IsNullOrWhiteSpace($rawStart)) {
                    $logoStartInRepaired = [double]$seg.StartSeconds
                    break
                }
                if ($rawStart -notmatch $timePattern) {
                    Write-Host "Χρησιμοποιήστε δευτερόλεπτα, mm:ss ή hh:mm:ss." -ForegroundColor Red
                    continue
                }
                $logoStartInRepaired = Convert-TimeToSeconds $rawStart
                if ($logoStartInRepaired -ge [double]$seg.EndSeconds) {
                    Write-Host "Ο χρόνος έναρξης είναι στο τέλος ή μετά το Cut End ($segEndFmt). Δώστε χρόνο εντός του τμήματος." -ForegroundColor Red
                    continue
                }
                if ($logoStartInRepaired -lt [double]$seg.StartSeconds) {
                    Write-Host "[ΠΛΗΡΟΦΟΡΙΑ] Ο χρόνος είναι πριν το Cut Start ($segStartFmt) — θα ξεκινήσει από την αρχή του τμήματος." -ForegroundColor Yellow
                    $logoStartInRepaired = [double]$seg.StartSeconds
                }
                break
            }

            $localStart = [math]::Max(0.0, $logoStartInRepaired - [double]$seg.StartSeconds)
            $maxRemaining = [math]::Max(0.0, $segDur - $localStart)
            $maxRemainingFmt = Convert-SecondsToTime $maxRemaining

            while ($true) {
                $rawDur = Read-Host "Διάρκεια προβολής (Enter για έως το τέλος του τμήματος: $maxRemainingFmt)"
                if ([string]::IsNullOrWhiteSpace($rawDur)) {
                    $effectiveDur = $maxRemaining
                    break
                }
                if ($rawDur -notmatch $timePattern) {
                    Write-Host "Χρησιμοποιήστε δευτερόλεπτα, mm:ss ή hh:mm:ss." -ForegroundColor Red
                    continue
                }
                $parsedDur = Convert-TimeToSeconds $rawDur
                if ($parsedDur -le 0) {
                    Write-Host "Η διάρκεια πρέπει να είναι μεγαλύτερη από 0." -ForegroundColor Red
                    continue
                }
                if ($parsedDur -gt $maxRemaining) {
                    Write-Host "[ΠΛΗΡΟΦΟΡΙΑ] Η διάρκεια περιορίστηκε στο υπόλοιπο του τμήματος ($maxRemainingFmt) ώστε να μην επεκταθεί στο επόμενο." -ForegroundColor Yellow
                    $effectiveDur = $maxRemaining
                } else {
                    $effectiveDur = $parsedDur
                }
                break
            }

            $fadeI = Read-Host "Διάρκεια Fade-In σε δευτερόλεπτα (Enter για 0)"
            $fadeO = Read-Host "Διάρκεια Fade-Out σε δευτερόλεπτα (Enter για 0)"
            if ([string]::IsNullOrWhiteSpace($fadeI) -or ($fadeI -notmatch '^\d+(\.\d+)?$')) { $fadeI = "0" }
            if ([string]::IsNullOrWhiteSpace($fadeO) -or ($fadeO -notmatch '^\d+(\.\d+)?$')) { $fadeO = "0" }

            $mergedLogoStart = $timelineOffset + $localStart
            $mergedLogoStartStr = Convert-SecondsToTime $mergedLogoStart
            $mergedLogoDurStr = Convert-SecondsToTime $effectiveDur

            $recalculated.Add(@{
                File     = $chosenLogo
                Start    = $mergedLogoStartStr
                Duration = $mergedLogoDurStr
                FadeIn   = $fadeI
                FadeOut  = $fadeO
            })

            Write-Host ("[ΕΠΑΝΥΠΟΛΟΓΙΣΜΟΣ] Συνενωμένο βίντεο -> Έναρξη: {0} | Διάρκεια: {1} | Fade-In: {2}s | Fade-Out: {3}s" -f $mergedLogoStartStr, $mergedLogoDurStr, $fadeI, $fadeO) -ForegroundColor Green

            $moreAns = Read-Host "Προσθήκη κι άλλου logo schedule για το ίδιο τμήμα $($i + 1); (Y/N, προεπιλογή N)"
            $wantsMore = $moreAns -match '^[YyΝν]$'
        }

            $timelineOffset += $segDur
        }
    }

    if ($recalculated.Count -gt 0) {
        $script:logoSchedules = @($recalculated)
        Save-Config
        Write-Host "`n========================================================" -ForegroundColor Green
        Write-Host " ΕΠΑΝΥΠΟΛΟΓΙΣΜΕΝΑ SCHEDULES ΓΙΑ ΤΟ ΣΥΝΕΝΩΜΕΝΟ ΒΙΝΤΕΟ" -ForegroundColor Green
        Write-Host "========================================================" -ForegroundColor Green
        for ($k = 0; $k -lt $script:logoSchedules.Count; $k++) {
            $s = $script:logoSchedules[$k]
            Write-Host (" [{0}] {1} | Έναρξη: {2} | Διάρκεια: {3} | Fade-In: {4}s | Fade-Out: {5}s" -f ($k + 1), [System.IO.Path]::GetFileName($s.File), $s.Start, $s.Duration, $s.FadeIn, $s.FadeOut) -ForegroundColor Cyan
        }
    } else {
        Write-Host "`n[INFO] Δεν καταχωρήθηκαν νέα schedules — διατηρούνται τα υπάρχοντα." -ForegroundColor Yellow
    }
}

# --- ΚΥΡΙΩΣ ΜΕΝΟΥ ---
while ($true) {
    Clear-Host
    $currentVersion = Get-LatestVersion
    Write-Host "========================================================" -ForegroundColor Cyan
    Write-Host "   FFMPEG MEDIA TOOLKIT - Έκδοση $currentVersion" -ForegroundColor Cyan
    Write-Host "========================================================" -ForegroundColor Cyan
    Write-Host " -- ΡΥΘΜΙΣΕΙΣ LOGO (Αρχεία, θέσεις, πλάτη & χρονισμοί) --" -ForegroundColor Magenta
    Write-Host " 01. Ορισμός Διαδρομής FFmpeg       [$script:ffmpegPath]"
    Write-Host " 02. Ορισμός Διαδρομής FFprobe      [$script:ffprobePath]"
    Write-Host " 03. Ορισμός Φακέλου Λογοτύπων     [$script:logoDirPath]"
    Write-Host " 04. Ορισμός Θέσης Logo (X:Y)       [$script:logoPosition]"
    Write-Host " 05. Ορισμός Πλάτους Logo (px)      [$script:logoWidth px]"
    Write-Host " 06. Ορισμός Διαφάνειας Logo (%)    [$script:logoOpacity %]"
    Write-Host " 07. Διαχείριση Schedules Logo      [Σύνολο: $($script:logoSchedules.Count) διαστήματα]" -ForegroundColor Green
    Write-Host ""
    Write-Host " -- ΡΥΘΜΙΣΕΙΣ BANNER (Λευκό πλαίσιο με κείμενα τίτλων) --" -ForegroundColor Magenta
    Write-Host " 08. Ορισμός Θέσης Banner (X:Y)     [$script:bannerPosition]"
    Write-Host " 09. Ορισμός Πλάτους Banner (px)    [$script:bannerWidth px]"
    Write-Host " 10. Ορισμός Διαφάνειας Banner (%)  [$script:bannerOpacity %]"
    Write-Host " 11. Ορισμός Χρόνου Fade-Out Banner [$script:logoFadeOut]"
    Write-Host " 12. Ορισμός Χρόνου Preview         [$script:previewTime]"
    Write-Host "--------------------------------------------------------" -ForegroundColor Cyan
    Write-Host " -- ΜΕΜOΝΩΜΕΝΕΣ ΛΕΙΤΟΥΡΓΙΕΣ --" -ForegroundColor Yellow
    Write-Host " 1. Επιδιόρθωση Βίντεο (Lossless Fix)"
    Write-Host " 2. Αφαίρεση Διαφημίσεων / Κοπή (Επιλογή mkv/mp4 & 16:9/4:3/Default)"
    Write-Host " 3. Συνένωση Βίντεο (Concat)"
    Write-Host " 4. Επικάλυψη Logo & Banner (Με Preview Frame)"
    Write-Host " 5. Ενίσχυση Διαλόγων / Διπλό Κανάλι Ήχου"
    Write-Host " 6. Μετατροπή 16:9 σε 4:3 (Crop 1440x1080)"
    Write-Host ""
    Write-Host " -- ΣΥΝΔΥΑΣΤΙΚΕΣ ΛΕΙΤΟΥΡΓΙΕΣ (Προεπιλογές: Φορμά .mkv, Αρχική Αναλογία) --" -ForegroundColor Yellow
    Write-Host " 7. Pipeline 1: [Επιδιόρθωση -> Κοπή -> Συνένωση]"
    Write-Host " 8. Pipeline 2: [Επιδιόρθωση -> Κοπή + Crop 4:3 -> Συνένωση (μία κωδικοποίηση)]"
    Write-Host " 9. Full TV Pipeline: [Επιδιόρθωση -> Κοπή + Συνένωση + Overlay (μία κωδικοποίηση)]"
    Write-Host " 10. Full TV Pipeline + Audio: [Pipeline 9 -> Audio Boost (χωρίς νέα κωδικοποίηση βίντεο)]"
    Write-Host ""
    Write-Host " H. Ιστορικό Αλλαγών (Changelog) & Προσθήκη Αλλαγής" -ForegroundColor Cyan
    Write-Host " Q. Έξοδος" -ForegroundColor Red
    Write-Host "========================================================" -ForegroundColor Cyan

    $choice = Read-Host "Επιλέξτε λειτουργία (01-12, 1-10, H ή Q)"

    if ($choice -eq 'q' -or $choice -eq 'Q') { break }
    if ($choice -match '^[HhΗη]$') {
        Show-Changelog
        continue
    }

    switch ($choice) {
        "01" { Set-FFmpegPath }
        "02" { Set-FFprobePath }
        "03" { Set-LogoDirPath }
        "04" { Set-LogoPosition }
        "05" { Set-LogoWidth }
        "06" { Set-LogoOpacity }
        "07" { Set-LogoSchedules }
        "08" { Set-BannerPosition }
        "09" { Set-BannerWidth }
        "10" { Set-BannerOpacity }
        "11" { Set-LogoFadeOut }
        "12" { Set-PreviewTime }
        "1" {
            $f = Get-ValidInputFile "Σύρετε το αρχείο ή τον φάκελο βίντεο:"
            if ($f) { Repair-Video $f }
            Read-Host "`nΠιέστε Enter για να επιστρέψετε στο μενού..."
        }
        "2" {
            $f = Get-ValidInputFile "Σύρετε το αρχείο ή τον φάκελο βίντεο:"
            if ($f) { Cut-Video $f "" "" }
            Read-Host "`nΠιέστε Enter για να επιστρέψετε στο μενού..."
        }
        "3" {
            $files = [System.Collections.Generic.List[string]]::new()
            do {
                $f = Get-ValidInputFile "Σύρετε αρχείο/φάκελο για συνένωση (Enter για τέλος):"
                if (-not $f) { break }
                $files.Add($f)
            } while ($true)
            if ($files.Count -gt 0) {
                $outDir = Get-ValidOutputDir (Split-Path $files[0] -Parent)
                Concat-Videos $files $outDir "mkv"
            }
            Read-Host "`nΠιέστε Enter για να επιστρέψετε στο μενού..."
        }
        "4" {
            $f = Get-ValidInputFile "Σύρετε το αρχείο ή τον φάκελο βίντεο:"
            if ($f) {
                $outDir = Get-ValidOutputDir (Split-Path $f -Parent)
                Apply-OverlayBanner $f $outDir
            }
            Read-Host "`nΠιέστε Enter για να επιστρέψετε στο μενού..."
        }
        "5" {
            $f = Get-ValidInputFile "Σύρετε το αρχείο ή τον φάκελο βίντεο:"
            if ($f) {
                $outDir = Get-ValidOutputDir (Split-Path $f -Parent)
                Apply-AudioBooster $f $outDir
            }
            Read-Host "`nΠιέστε Enter για να επιστρέψετε στο μενού..."
        }
        "6" {
            $f = Get-ValidInputFile "Σύρετε το αρχείο ή τον φάκελο βίντεο:"
            if ($f) {
                $outDir = Get-ValidOutputDir (Split-Path $f -Parent)
                Convert-Crop43 $f $outDir
            }
            Read-Host "`nΠιέστε Enter για να επιστρέψετε στο μενού..."
        }
        "7" {
            $files = [System.Collections.Generic.List[string]]::new()
            do {
                $f = Get-ValidInputFile "Σύρετε αρχείο/φάκελο βίντεο (Enter για τέλος):"
                if (-not $f) { break }
                $files.Add($f)
            } while ($true)
            
            if ($files.Count -gt 0) {
                $outDir = Get-ValidOutputDir (Split-Path $files[0] -Parent)
                $encodingOptions = Get-VideoEncodingOptions
                $repairedList = Invoke-BatchRepair $files
                $fixedFiles = [System.Collections.Generic.List[string]]::new()
                foreach ($item in $repairedList) { $fixedFiles.Add($item.RepairedFile) }

                $finalFiles = [System.Collections.Generic.List[string]]::new()
                if ($repairedList.Count -gt 0) {
                    $cutItems = Read-BatchCutRanges $repairedList
                    Write-Host "`n========================================================" -ForegroundColor Cyan
                    Write-Host "   ΦΑΣΗ 3/3: ΚΟΠΗ & ΣΥΝΕΝΩΣΗ ΑΡΧΕΙΩΝ" -ForegroundColor Cyan
                    Write-Host "========================================================" -ForegroundColor Cyan
                    foreach ($item in $cutItems) {
                        $cut = Cut-Video $item.RepairedFile "mkv" "1" $encodingOptions $false $item.CutRange
                        if ($cut) { $finalFiles.Add($cut) }
                    }
                }
                
                $merged = $null
                if ($finalFiles.Count -gt 0) {
                    $merged = Concat-Videos $finalFiles $outDir "mkv"
                }
                
                Safe-Clear-TempFiles $fixedFiles $finalFiles $merged $null $null
            }
            Read-Host "`nΠιέστε Enter για να επιστρέψετε στο μενού..."
        }
        "8" {
            $files = [System.Collections.Generic.List[string]]::new()
            do {
                $f = Get-ValidInputFile "Σύρετε αρχείο/φάκελο βίντεο (Enter για τέλος):"
                if (-not $f) { break }
                $files.Add($f)
            } while ($true)

            if ($files.Count -gt 0) {
                $outDir = Get-ValidOutputDir (Split-Path $files[0] -Parent)
                $encodingOptions = Get-VideoEncodingOptions
                $repairedList = Invoke-BatchRepair $files
                $fixedFiles = [System.Collections.Generic.List[string]]::new()
                foreach ($item in $repairedList) { $fixedFiles.Add($item.RepairedFile) }

                $finalFiles = [System.Collections.Generic.List[string]]::new()
                if ($repairedList.Count -gt 0) {
                    $cutItems = Read-BatchCutRanges $repairedList
                    Write-Host "`n========================================================" -ForegroundColor Cyan
                    Write-Host "   ΦΑΣΗ 3/3: ΚΟΠΗ (CROP 4:3) & ΣΥΝΕΝΩΣΗ ΑΡΧΕΙΩΝ" -ForegroundColor Cyan
                    Write-Host "========================================================" -ForegroundColor Cyan
                    foreach ($item in $cutItems) {
                        $cut = Cut-Video $item.RepairedFile "mkv" "1" $encodingOptions $true $item.CutRange
                        if ($cut) { $finalFiles.Add($cut) }
                    }
                }
                
                $merged = $null
                if ($finalFiles.Count -gt 0) {
                    $merged = Concat-Videos $finalFiles $outDir "mkv" "Output_43_Cleaned.mkv"
                }
                
                Safe-Clear-TempFiles $fixedFiles $finalFiles $merged $null $null
            }
            Read-Host "`nΠιέστε Enter για να επιστρέψετε στο μενού..."
        }
        "9" {
            $files = [System.Collections.Generic.List[string]]::new()
            do {
                $f = Get-ValidInputFile "Σύρετε αρχείο/φάκελο βίντεο (Enter για τέλος):"
                if (-not $f) { break }
                $files.Add($f)
            } while ($true)

            if ($files.Count -gt 0) {
                $outDir = Get-ValidOutputDir (Split-Path $files[0] -Parent)
                $encodingOptions = Get-VideoEncodingOptions
                $repairedList = Invoke-BatchRepair $files
                $fixedFiles = [System.Collections.Generic.List[string]]::new()
                foreach ($item in $repairedList) { $fixedFiles.Add($item.RepairedFile) }

                $segments = [System.Collections.Generic.List[object]]::new()
                if ($repairedList.Count -gt 0) {
                    $cutItems = Read-BatchCutRanges $repairedList
                    foreach ($item in $cutItems) {
                        $segments.Add(@{
                            OriginalFile = $item.OriginalFile
                            File         = $item.RepairedFile
                            Start        = $item.CutRange.Start
                            End          = $item.CutRange.End
                            StartSeconds = $item.CutRange.StartSeconds
                            EndSeconds   = $item.CutRange.EndSeconds
                        })
                    }
                    Show-ConcatenatedTimeline $segments
                    Read-SegmentLogoSchedules $segments
                    Write-Host "`n========================================================" -ForegroundColor Cyan
                    Write-Host "   ΦΑΣΗ 3/3: ΚΟΠΗ, ΣΥΝΕΝΩΣΗ & ΕΠΙΚΑΛΥΨΗ OVERLAY" -ForegroundColor Cyan
                    Write-Host "========================================================" -ForegroundColor Cyan
                }

                $overlayed = $null
                $targetOverlayPath = Join-Path $outDir "Merged_Final_noSign.mkv"

                if ($segments.Count -gt 0) {
                    $overlayed = Apply-OverlayBanner $null $outDir $encodingOptions $segments
                }

                Safe-Clear-TempFiles $fixedFiles $null $null $overlayed $targetOverlayPath
            }
            Read-Host "`nΠιέστε Enter για να επιστρέψετε στο μενού..."
        }
        default {
            if ($choice -eq "10") {
                $files = [System.Collections.Generic.List[string]]::new()
                do {
                    $f = Get-ValidInputFile "Σύρετε αρχείο/φάκελο βίντεο (Enter για τέλος):"
                    if (-not $f) { break }
                    $files.Add($f)
                } while ($true)

                if ($files.Count -gt 0) {
                    $outDir = Get-ValidOutputDir (Split-Path $files[0] -Parent)
                    $encodingOptions = Get-VideoEncodingOptions
                    $repairedList = Invoke-BatchRepair $files
                    $fixedFiles = [System.Collections.Generic.List[string]]::new()
                    foreach ($item in $repairedList) { $fixedFiles.Add($item.RepairedFile) }

                    $segments = [System.Collections.Generic.List[object]]::new()
                    if ($repairedList.Count -gt 0) {
                        $cutItems = Read-BatchCutRanges $repairedList
                        foreach ($item in $cutItems) {
                            $segments.Add(@{
                                OriginalFile = $item.OriginalFile
                                File         = $item.RepairedFile
                                Start        = $item.CutRange.Start
                                End          = $item.CutRange.End
                                StartSeconds = $item.CutRange.StartSeconds
                                EndSeconds   = $item.CutRange.EndSeconds
                            })
                        }
                        Show-ConcatenatedTimeline $segments
                        Read-SegmentLogoSchedules $segments
                        Write-Host "`n========================================================" -ForegroundColor Cyan
                        Write-Host "   ΦΑΣΗ 3/3: ΚΟΠΗ, ΣΥΝΕΝΩΣΗ, OVERLAY & AUDIO BOOST" -ForegroundColor Cyan
                        Write-Host "========================================================" -ForegroundColor Cyan
                    }

                    $overlayed = $null
                    $targetOverlayPath = Join-Path $outDir "Merged_Final_noSign.mkv"
                    $audioOutput = $null

                    if ($segments.Count -gt 0) {
                        $overlayed = Apply-OverlayBanner $null $outDir $encodingOptions $segments
                        if ($overlayed) {
                            $audioOutput = Apply-AudioBooster $overlayed $outDir
                        }
                    }

                    $additionalTempFiles = if ($audioOutput) { @($overlayed) } else { $null }
                    Safe-Clear-TempFiles $fixedFiles $null $null $overlayed $targetOverlayPath $additionalTempFiles
                }
                Read-Host "`nΠιέστε Enter για να επιστρέψετε στο μενού..."
            } else {
                Write-Host "Μη έγκυρη επιλογή. Πιέστε Enter για συνέχεια..." -ForegroundColor Red
                Read-Host
            }
        }
    }
}