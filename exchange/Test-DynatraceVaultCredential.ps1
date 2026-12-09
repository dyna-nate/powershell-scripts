<#
.SYNOPSIS
    Create a username/password entry in the Dynatrace Credential Vault, or check what the API returns for one.

.DESCRIPTION
    Experiment for the credential-vault branch. Nothing is stored on disk and nothing is hard-coded: the tenant,
    the access token, the vault entry ID and the secret are all prompted for.

    Uses the Platform Credential Vault API (https://<env>.apps.dynatrace.com/platform/credential-vault/v1/entries).
    Authentication is a platform token or OAuth access token sent as a Bearer token:
      Create  needs the scope credential-vault:entries:write
      Test    needs the scope credential-vault:entries:read

    Test reads the entry and lists the fields that came back. The documentation says the API returns metadata only
    and never the username or password. This script shows whether that is true for your tenant: it prints the field
    names it received and says whether a username or password field was among them. It never prints a secret.

.PARAMETER Action
    Create or Test.
.PARAMETER Tenant
    Tenant URL or environment ID, for example https://abc12345.apps.dynatrace.com. Prompted for when omitted.
.PARAMETER EntryId
    Vault entry ID (CREDENTIALS_VAULT-...), for Test. Prompted for when omitted.

.EXAMPLE
    .\Test-DynatraceVaultCredential.ps1 -Action Create
.EXAMPLE
    .\Test-DynatraceVaultCredential.ps1 -Action Test
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet("Create", "Test")][string]$Action,
    [string]$Tenant,
    [string]$EntryId
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function ConvertTo-PlainText {
    param([System.Security.SecureString]$Secure)
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

if (-not $Tenant) { $Tenant = Read-Host "Tenant URL or environment ID (for example https://abc12345.apps.dynatrace.com)" }
$Tenant = $Tenant.Trim().TrimEnd("/")
if ($Tenant -notmatch '^https?://') { $Tenant = "https://$Tenant.apps.dynatrace.com" }
if ($Tenant -notmatch '^https://[A-Za-z0-9\-]+\.apps\.dynatrace\.com$') {
    throw "Tenant must look like https://<environment-id>.apps.dynatrace.com (got '$Tenant')."
}
$base = "$Tenant/platform/credential-vault/v1/entries"

$tokenSecure = Read-Host "Platform token or OAuth access token" -AsSecureString
$token = ConvertTo-PlainText $tokenSecure
if ([string]::IsNullOrWhiteSpace($token)) { throw "No token entered." }
$headers = @{ Authorization = "Bearer $token"; Accept = "application/json" }

function Show-ApiError {
    param($ErrorRecord)
    $status = $null
    if ($ErrorRecord.Exception.Response) { $status = [int]$ErrorRecord.Exception.Response.StatusCode }
    $detail = $ErrorRecord.ErrorDetails.Message
    Write-Host "Request failed (HTTP $status): $($ErrorRecord.Exception.Message)" -ForegroundColor Red
    if ($detail) { Write-Host $detail -ForegroundColor Red }
    if ($status -in 401, 403) { Write-Host "The token was rejected or lacks the required scope." -ForegroundColor Yellow }
}

try {
    switch ($Action) {
        "Create" {
            $name = Read-Host "Name for the credential entry (for example Exchange collector account)"
            $user = Read-Host "Username (DOMAIN\user)"
            $pass = ConvertTo-PlainText (Read-Host "Password" -AsSecureString)
            $body = @{
                name            = $name
                description     = "Account the Exchange queue metrics collector runs as."
                type            = "USERNAME_PASSWORD"
                scopes          = @("APP_ENGINE")
                ownerAccessOnly = $true
                user            = $user
                password        = $pass
            } | ConvertTo-Json -Depth 4
            try {
                $r = Invoke-RestMethod -Uri $base -Method Post -Headers $headers -ContentType "application/json" -Body ([Text.Encoding]::UTF8.GetBytes($body))
            }
            finally { $body = $null; $pass = $null }
            Write-Host "Created. Vault entry ID: $($r.id)" -ForegroundColor Green
            Write-Host "Use it with:  .\Test-DynatraceVaultCredential.ps1 -Action Test -EntryId $($r.id)"
        }
        "Test" {
            if (-not $EntryId) { $EntryId = Read-Host "Vault entry ID (CREDENTIALS_VAULT-...)" }
            if ($EntryId -notmatch '^[A-Za-z0-9_\-]+$') { throw "Entry ID may only contain letters, digits, dash and underscore." }
            $r = Invoke-RestMethod -Uri "$base/$EntryId" -Method Get -Headers $headers
            Write-Host "Entry found: '$($r.name)' (type $($r.type), scopes: $($r.scopes -join ', '))" -ForegroundColor Green
            $fields = @($r.PSObject.Properties.Name)
            Write-Host "Fields returned: $($fields -join ', ')"
            $secretFields = @($fields | Where-Object { $_ -match '^(user|username|password|token|secret)$' })
            if ($secretFields.Count) {
                Write-Host "The response contains: $($secretFields -join ', ')  (values not shown)" -ForegroundColor Yellow
            }
            else {
                Write-Host "The response has NO username or password. The API returned metadata only, as documented." -ForegroundColor Yellow
                Write-Host "A script on a server cannot read the secret through this API."
            }
        }
    }
}
catch { Show-ApiError $_; exit 1 }
finally { $token = $null; $headers = $null }
