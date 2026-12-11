#!/bin/sh
# Rebuild dist/ExchangeQueueMetrics.zip from the scripts in this folder. Run before committing script changes.
set -e
cd "$(dirname "$0")"
stage=$(mktemp -d)
pkg="$stage/ExchangeQueueMetrics"
mkdir -p "$pkg"
cp Install-ExchangeQueueMetrics.ps1 Send-ExchangeQueueMetrics.ps1 Send-ExchangeMailboxMetrics.ps1 Get-ExchangeQueues.ps1 "$pkg/"
cat > "$pkg/INSTALL.txt" <<'T'
Exchange queue and mailbox metrics for Dynatrace (offline install)

1. Extract this zip anywhere on the Exchange server, for example C:\Temp\ExchangeQueueMetrics.
   If the zip came from the internet, unblock it first (right-click the zip, Properties, Unblock), or after
   extracting run:  Get-ChildItem -Recurse | Unblock-File
2. Open an elevated (Administrator) PowerShell in that folder and run, with a group Managed Service Account (gMSA,
   no password stored):

   .\Install-ExchangeQueueMetrics.ps1 -SkipDownload -ServiceAccount 'DOMAIN\gMSAname$' -ExcludeEmpty -IncludeMailboxStats

   Keep the single quotes: the trailing $ is part of a gMSA name. The installer checks that this server can use
   the account and warns if it is not in Organization Management, then runs the collector once as the account
   before it schedules anything.

   With a normal service account and password, use instead:

   .\Install-ExchangeQueueMetrics.ps1 -SkipDownload -Credential (Get-Credential) -ExcludeEmpty -IncludeMailboxStats

   Enter the service account (DOMAIN\user) when prompted. Leave out -IncludeMailboxStats to skip the mailbox task.

   gMSA requirements (do not assume them, the installer checks): the account exists in AD; this server may retrieve
   its password and has run Install-ADServiceAccount (Test-ADServiceAccount must return True); the account is in
   the Organization Management role group, directly or through a security group, because Get-Queue is refused for
   the read-only roles; and it may 'Log on as a batch job'. See README.md in the repo.
3. To update later, extract a newer zip over the old folder and run the same command again.

Requires the Dynatrace OneAgent with the local metric API enabled (127.0.0.1:14499).
Details: README.md in the repo, "Server without access to GitHub".
T
rm -f dist/ExchangeQueueMetrics.zip
(cd "$stage" && zip -qr -X "$OLDPWD/dist/ExchangeQueueMetrics.zip" ExchangeQueueMetrics)
rm -rf "$stage"
unzip -l dist/ExchangeQueueMetrics.zip
