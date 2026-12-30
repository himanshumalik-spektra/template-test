<# Zava IQ lab: adds 6 sample emails and 1 meeting to the learner's own mailbox.
OLDER PORTAL (admin.cloudlabs.ai): Deployment Script Repository. Run As: System. Run On: after a successful deployment.
Parameter: azureuser = GET-AZUSER-UPN (CloudLabs fills in $azureuser). Nothing is sent to anyone except the learner. #>
$LearnerUpn = [string]$azureuser; $TimeZone = 'India Standard Time'
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$deadline = (Get-Date).AddMinutes(12)   # keep this below the script time limit
if ($LearnerUpn -notmatch '^[^@\s]+@[^@\s]+$') { throw 'The azureuser parameter is missing. Set it to GET-AZUSER-UPN.' }

$mails = @'
[
 {
  "fromName": "Maya Torres",
  "fromAddress": "maya.torres@zavaretail.example",
  "dayOffset": -1,
  "hourUtc": 21.2,
  "importance": "high",
  "subject": "Store 104: freezer F104-02 is still warming up",
  "body": "Hi,\n\nThe alarm on freezer F104-02 went off around midday and the unit is still warming up. We have stopped sales from it. The stock is still inside because freezer 1 is nearly full.\n\nI have not had a confirmed time from an engineer. INC-1041 is open.\n\nCan we cover this first when you visit tomorrow?\n\nMaya\nStore Manager, Store 104"
 },
 {
  "fromName": "Liam Chen",
  "fromAddress": "liam.chen@zavaretail.example",
  "dayOffset": -1,
  "hourUtc": 17.5,
  "importance": "normal",
  "subject": "RE: F104-02 door seal",
  "body": "Hi,\n\nThe seal for F104-02 is on back order. I expect it in 3 working days. I can ask a contractor to look at the unit sooner, but I need your approval for the call-out fee of 380 USD.\n\nLiam\nFacilities Lead"
 },
 {
  "fromName": "Priya Nair",
  "fromAddress": "priya.nair@zavaretail.example",
  "dayOffset": -1,
  "hourUtc": 15.0,
  "importance": "normal",
  "subject": "Reminder: use version 3.0 of the temperature policy",
  "body": "Hi all,\n\nSome stores still have the old food safety policy printed out. Version 2.0 is no longer valid. Please use ZR-FS-01 version 3.0. The discard rule has changed.\n\nPriya\nFood Safety Lead"
 },
 {
  "fromName": "Sofia Marin",
  "fromAddress": "sofia.marin@zavaretail.example",
  "dayOffset": -1,
  "hourUtc": 11.3,
  "importance": "high",
  "subject": "Supplier hold: Northfield mixed vegetables, lot NF-2231",
  "body": "Hi,\n\nNorthfield Frozen Foods has asked us to hold lot NF-2231 of Zava Mixed Vegetables 1kg while they check a packaging fault. This is a hold, not a recall. Stores 101, 104 and 108 received this lot.\n\nPlease confirm that your stores have removed it from sale.\n\nSofia\nSupply Chain Manager"
 },
 {
  "fromName": "Owen Brooks",
  "fromAddress": "owen.brooks@zavaretail.example",
  "dayOffset": -2,
  "hourUtc": 16.4,
  "importance": "normal",
  "subject": "What I need from the Store 104 visit",
  "body": "Hi,\n\nAfter your visit to Store 104, please send me one page: the freezer situation, the stock position, and whether the store has what it needs. I also want to know why some action items are still open.\n\nOwen\nHead of Operations"
 },
 {
  "fromName": "Sofia Marin",
  "fromAddress": "sofia.marin@zavaretail.example",
  "dayOffset": -5,
  "hourUtc": 14.0,
  "importance": "low",
  "subject": "Pantry price changes from next month",
  "body": "Hi all,\n\nPantry prices change on the first of next month. New shelf labels arrive the week before. No action is needed yet.\n\nSofia\nSupply Chain Manager"
 }
]
'@ | ConvertFrom-Json
$meeting = @'
{
 "subject": "Store 104 review: Zava Riverside",
 "dayOffset": 1,
 "startHour": 9,
 "minutes": 90,
 "location": "Store 104, Zava Riverside, Spokane",
 "body": "Attendees: Maya Torres (Store Manager), Priya Nair (Food Safety Lead), Liam Chen (Facilities Lead).\nPurpose: review the freezer problem, stock levels and open actions from the last visit.\nPlease bring: the last visit notes and the action tracker."
}
'@ | ConvertFrom-Json

function Get-GraphToken {
    if (Get-Command Get-CLToken -ErrorAction SilentlyContinue) { return [string](Get-CLToken -Service graph) }
    $t = (Get-AzAccessToken -ResourceUrl 'https://graph.microsoft.com').Token
    if ($t -is [securestring]) { return [Net.NetworkCredential]::new('', $t).Password }; return [string]$t
}
function Get-GraphRole([string]$Token) {
    # Reads the permission names inside the token. The token itself is never printed.
    try {
        $p = $Token.Split('.')[1].Replace('-', '+').Replace('_', '/'); $p += '=' * ((4 - $p.Length % 4) % 4)
        return @(([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($p)) | ConvertFrom-Json).roles)
    } catch { return @() }
}
function Invoke-Graph([string]$Method, [string]$Path, $Body, [switch]$Once) {
    # A new mailbox can take many minutes to appear, so "not found" is tried again until the deadline.
    # -Once: an unclear answer (no reply or a gateway timeout) is not repeated, because the email may already be on its way.
    while ($true) {
        $p = @{ Method = $Method; Uri = "https://graph.microsoft.com/v1.0/users/$([Uri]::EscapeDataString($LearnerUpn))$Path"; Headers = @{ Authorization = "Bearer $(Get-GraphToken)" }; SkipHttpErrorCheck = $true; UseBasicParsing = $true; TimeoutSec = 100 }
        if ($Body) { $p.Body = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json $Body -Depth 10 -Compress)); $p.ContentType = 'application/json; charset=utf-8' }
        $code = 0; $text = ''; $wait = 20
        try { $r = Invoke-WebRequest @p; $code = [int]$r.StatusCode; $text = [string]$r.Content; if ($r.Headers['Retry-After']) { $wait = [Math]::Min(120, [int]@($r.Headers['Retry-After'])[0]) } } catch { $text = $_.Exception.Message }
        if ($code -ge 200 -and $code -lt 300) { if ($text) { return $text | ConvertFrom-Json }; return }
        $repeat = $code -in 401, 403, 404, 429, 500, 502, 503 -or ($code -in 0, 504 -and -not $Once)
        if (-not $repeat -or (Get-Date).AddSeconds($wait) -gt $deadline) { throw "$Method $(($Path -split '\?')[0]) returned $code. $($text.Substring(0, [Math]::Min(300, $text.Length)))" }
        Write-Host "Waiting: answer $code"
        Start-Sleep -Seconds $wait
    }
}

$roles = Get-GraphRole (Get-GraphToken)
$canInsert = 'Mail.ReadWrite' -in $roles; $canSend = 'Mail.Send' -in $roles; $canMeet = 'Calendars.ReadWrite' -in $roles
Write-Host "Permissions found: Mail.ReadWrite=$canInsert Mail.Send=$canSend Calendars.ReadWrite=$canMeet"
$today = (Get-Date).ToUniversalTime().Date; $marker = 'Zava Lab'; $done = 0; $problems = @()

if (-not $canInsert -and -not $canSend) { $problems += 'The system identity has no Mail.ReadWrite or Mail.Send permission. No emails were added.' }
else {
    $have = @(); if ($canInsert) { $have = @((Invoke-Graph GET '/mailFolders/inbox/messages?$select=subject&$top=100').value.subject) }
    foreach ($m in $mails) {
        if ($m.subject -in $have) { $done++; Write-Host "Already there: $($m.subject)"; continue }
        try {
            if ($canInsert) {
                # Placed straight into the inbox, so it shows the sample sender and date. 0x0E07 = 1 stores it as received, not as a draft.
                $who = @{ emailAddress = @{ name = $m.fromName; address = $m.fromAddress } }; $when = $today.AddDays($m.dayOffset).AddHours($m.hourUtc).ToString('yyyy-MM-ddTHH:mm:ssZ')
                $null = Invoke-Graph POST '/mailFolders/inbox/messages' @{ subject = $m.subject; importance = $m.importance; categories = @($marker); from = $who; sender = $who; toRecipients = @(@{ emailAddress = @{ address = $LearnerUpn } })
                    body = @{ contentType = 'Text'; content = $m.body }; singleValueExtendedProperties = @(@{ id = 'Integer 0x0E07'; value = '1' }, @{ id = 'SystemTime 0x0E06'; value = $when }, @{ id = 'SystemTime 0x0039'; value = $when }) }
            } else {
                # Sent from the learner to the learner, so the sample sender is named in the first line.
                $null = Invoke-Graph POST '/sendMail' -Once -Body @{ saveToSentItems = $false; message = @{ subject = $m.subject; importance = $m.importance; toRecipients = @(@{ emailAddress = @{ address = $LearnerUpn } }); body = @{ contentType = 'Text'; content = "From: $($m.fromName)`n`n$($m.body)" } } }
            }
            $done++; Write-Host "Added: $($m.subject)"
        } catch { $problems += "Email '$($m.subject)': $($_.Exception.Message)" }   # one failure does not repeat the others
    }
}

$meetingState = 'Missing'
if (-not $canMeet) { $problems += 'The system identity has no Calendars.ReadWrite permission. The learner adds the meeting.' }
else {
    try {
        $day = [TimeZoneInfo]::ConvertTimeFromUtc((Get-Date).ToUniversalTime(), [TimeZoneInfo]::FindSystemTimeZoneById($TimeZone)).Date.AddDays(1)
        $start = $day.AddHours($meeting.startHour)
        $old = @((Invoke-Graph GET "/calendarView?startDateTime=$($day.AddDays(-1).ToString('s'))Z&endDateTime=$($day.AddDays(2).ToString('s'))Z&`$select=subject").value.subject)
        if ($meeting.subject -notin $old) {
            # No attendees are added, because that would send invitations. Their names are in the description.
            $null = Invoke-Graph POST '/events' -Once -Body @{ subject = $meeting.subject; categories = @($marker); isReminderOn = $false; location = @{ displayName = $meeting.location }; body = @{ contentType = 'Text'; content = $meeting.body }
                start = @{ dateTime = $start.ToString('s'); timeZone = $TimeZone }; end = @{ dateTime = $start.AddMinutes($meeting.minutes).ToString('s'); timeZone = $TimeZone } }
        }
        $meetingState = 'Ready'
    } catch { $problems += "Meeting: $($_.Exception.Message)" }
}
$ok = $done -eq @($mails).Count
$message = "Sample emails: $done of $(@($mails).Count). Meeting: $meetingState. $($problems -join ' ')".Trim()
Write-Host $message
Push-OutputBinding -Name Response -Value ([HttpResponseContext]@{
    StatusCode = [System.Net.HttpStatusCode]::OK
    Body       = (@{ Status = $(if ($ok) { 'Succeeded' } else { 'Failed' }); Message = $message } | ConvertTo-Json)
})
