# Safe local cluster start/readiness/read-only-check/stop reproduction.
# Does not touch production, does not modify data, writes only logs alongside evidence.
param(
  [string]$EvidenceDir = (Join-Path $PSScriptRoot '..\cluster-runs')
)
$ErrorActionPreference = 'Stop'
$pgBin = 'C:\Program Files\PostgreSQL\17\bin'
$localCluster = Join-Path $env:USERPROFILE 'Documents\ChatGPT\Парсеры для Андромеды\postgres-local-copy-academic-data-2026\cluster'
$localLog = Join-Path (Split-Path -Parent $localCluster) 'postgres-local.log'
$tempCluster = Join-Path $env:TEMP 'opencode\pg_audit_tmp\data'
$tempLog = Join-Path (Split-Path -Parent $tempCluster) 'server.log'
New-Item -ItemType Directory -Force -Path $EvidenceDir | Out-Null
$logPath = Join-Path $EvidenceDir ("successful-rerun-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + ".log")

function Log([string]$text) {
  $line = "[{0}] {1}" -f (Get-Date -Format o), $text
  Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
  Write-Host $line
}

function Wait-Ready([string]$hostAddr, [int]$port, [int]$attempts = 30) {
  for ($i = 0; $i -lt $attempts; $i++) {
    & "$pgBin\pg_isready.exe" -h $hostAddr -p $port -t 2 *> $null
    if ($LASTEXITCODE -eq 0) { return $true }
    Start-Sleep -Milliseconds 500
  }
  return $false
}

function Run-Cluster([string]$label, [string]$clusterDir, [string]$logFile, [int]$port, [string]$psqlUser, [string]$psqlDb, [string]$query) {
  Log "=== $label ==="
  if (-not (Test-Path (Join-Path $clusterDir 'PG_VERSION'))) {
    Log "SKIP: cluster directory not found: $clusterDir"
    return 1
  }
  & "$pgBin\pg_isready.exe" -h 127.0.0.1 -p $port -t 2 *> $null
  if ($LASTEXITCODE -ne 0) {
    Log "starting PostgreSQL cluster at $clusterDir on 127.0.0.1:$port"
    $startLog = Join-Path $EvidenceDir ("pg_ctl-start-port$port.out.log")
    $startErr = Join-Path $EvidenceDir ("pg_ctl-start-port$port.err.log")
    $argLine = "-D `"$clusterDir`" -l `"$logFile`" -o `"-h 127.0.0.1 -p $port`" start"
    $proc = Start-Process -FilePath "$pgBin\pg_ctl.exe" -ArgumentList $argLine -WindowStyle Hidden -PassThru -RedirectStandardOutput $startLog -RedirectStandardError $startErr
    Log "pg_ctl start launcher pid=$($proc.Id)"
  } else {
    Log "cluster already running on port $port"
  }
  $ready = Wait-Ready '127.0.0.1' $port
  Log "pg_isready=$ready"
  if (-not $ready) { return 1 }
  Log "read-only SELECT: $query"
  $result = & "$pgBin\psql.exe" -w -h 127.0.0.1 -p $port -U $psqlUser -d $psqlDb -At -F '|' -c "SET default_transaction_read_only = on; $query" 2>&1
  $rc = $LASTEXITCODE
  Log ("psql exit=$rc output=" + (($result | Out-String).Trim()))
  Log "stopping cluster (pg_ctl stop -m fast)"
  $stopLog = Join-Path $EvidenceDir ("pg_ctl-stop-port$port.out.log")
  $stopErr = Join-Path $EvidenceDir ("pg_ctl-stop-port$port.err.log")
  $stopArgLine = "-D `"$clusterDir`" stop -m fast"
  $stopProc = Start-Process -FilePath "$pgBin\pg_ctl.exe" -ArgumentList $stopArgLine -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput $stopLog -RedirectStandardError $stopErr
  Log ("pg_ctl stop exit=$($stopProc.ExitCode)")
  return $rc
}

$rc1 = Run-Cluster 'local safe copy academic_data_2026_dev (PG 17.4)' $localCluster $localLog 55432 'academic_data_local_reader' 'academic_data_2026_dev' "select current_database(), current_user, current_setting('server_version'); select version_num from academic_data_alembic_version; select count(*) from information_schema.tables where table_schema='public' and table_type='BASE TABLE';"
$rc2 = Run-Cluster 'temporary head schema probe audit_schema_dev (PG 17.4)' $tempCluster $tempLog 55435 'postgres' 'audit_schema_dev' "select current_database(), current_user, current_setting('server_version'); select version_num from academic_data_alembic_version; select count(*) from information_schema.tables where table_schema='public' and table_type='BASE TABLE';"
Log "FINAL_EXIT local=$rc1 temp=$rc2"
if ($rc1 -ne 0 -or $rc2 -ne 0) { exit 1 }
