# Command-line launcher for the fitcher image on Windows: one short command instead of a long `docker run`.
# It only wraps Docker, so every file it creates lives in the Docker volume (default: fitcher-data).
$ErrorActionPreference = 'Stop'

$Name = if ($env:FITCHER_CONTAINER) { $env:FITCHER_CONTAINER } else { 'fitcher' }
$Image = if ($env:FITCHER_IMAGE) { $env:FITCHER_IMAGE } else { 'ghcr.io/nguyenminh1301/fitcher' }
$Volume = if ($env:FITCHER_VOLUME) { $env:FITCHER_VOLUME } else { 'fitcher-data' }
$Port = if ($env:FITCHER_PORT) { $env:FITCHER_PORT } else { '3000' }
$WaitSeconds = if ($env:FITCHER_WAIT_SECONDS) { [int]$env:FITCHER_WAIT_SECONDS } else { 180 }

function Fail($Message) {
    [Console]::Error.WriteLine("fitcher: $Message")
    exit 1
}

# Runs docker and returns its output; $LASTEXITCODE tells whether it succeeded.
function Docker {
    & docker @args 2>$null
}

function Assert-Docker {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        Fail 'Docker is not installed. Install Docker Desktop from https://docs.docker.com/get-docker/ and run this again.'
    }
    Docker info | Out-Null
    if ($LASTEXITCODE -ne 0) { Fail 'Docker is installed but not running.' }
}

function Test-Container {
    Docker container inspect $Name | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Test-Running {
    $state = Docker container inspect -f '{{.State.Running}}' $Name
    return ($LASTEXITCODE -eq 0 -and "$state".Trim() -eq 'true')
}

# The port the container publishes, which stays what it was when the container was created.
function Get-PublishedPort {
    $mapping = Docker port $Name '3000/tcp' | Select-Object -First 1
    if ($mapping) { return ("$mapping" -split ':')[-1].Trim() }
    return $null
}

function Get-Url {
    $published = Get-PublishedPort
    if ($published) { return "http://localhost:$published" }
    return "http://localhost:$Port"
}

function New-Container {
    if ($Port -notmatch '^\d+$') { Fail "FITCHER_PORT must be a number, got '$Port'." }
    & docker run -d --name $Name --restart unless-stopped `
        -p "127.0.0.1:${Port}:3000" `
        -v "${Volume}:/data" `
        --add-host=host.docker.internal:host-gateway `
        $Image | Out-Null
    if ($LASTEXITCODE -ne 0) { Fail 'docker run failed.' }
}

function Wait-Healthy {
    Write-Host 'Waiting for fitcher to start...'
    $waited = 0
    while ($waited -lt $WaitSeconds) {
        $health = Docker container inspect -f '{{.State.Health.Status}}' $Name
        if ("$health".Trim() -eq 'healthy') { return }
        if (-not (Test-Running)) {
            [Console]::Error.WriteLine('fitcher: the container stopped. Last log lines:')
            & docker logs --tail 20 $Name
            exit 1
        }
        Start-Sleep -Seconds 2
        $waited += 2
    }
    Fail "fitcher did not become healthy within ${WaitSeconds}s. Run 'fitcher logs' to see why."
}

function Invoke-Start {
    Assert-Docker
    if (Test-Running) { Write-Host "fitcher is already running at $(Get-Url)"; return }
    if (Test-Container) {
        & docker start $Name | Out-Null
    } else {
        Write-Host 'Starting fitcher (the first start downloads the image)...'
        New-Container
    }
    Wait-Healthy
    Write-Host "fitcher is running at $(Get-Url)"
}

function Invoke-Stop {
    Assert-Docker
    if (-not (Test-Container)) { Fail "fitcher is not installed here. Run 'fitcher start' first." }
    & docker stop $Name | Out-Null
    Write-Host "fitcher stopped. Your data stays in the '$Volume' volume."
}

function Invoke-Status {
    Assert-Docker
    if (-not (Test-Container)) { Write-Host "fitcher is not installed here. Run 'fitcher start'."; return }
    $state = Docker container inspect -f '{{.State.Status}}' $Name
    $health = Docker container inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' $Name
    Write-Host "state:  $("$state".Trim()) (health: $("$health".Trim()))"
    Write-Host "url:    $(Get-Url)"
    Write-Host "image:  $((Docker container inspect -f '{{.Config.Image}}' $Name))"
    Write-Host "volume: $Volume"
}

function Invoke-Logs {
    Assert-Docker
    if (-not (Test-Container)) { Fail "fitcher is not installed here. Run 'fitcher start' first." }
    & docker logs -f --tail 100 $Name
}

function Invoke-Upgrade {
    Assert-Docker
    Write-Host 'Downloading the latest image...'
    & docker pull $Image
    if ($LASTEXITCODE -ne 0) { Fail 'docker pull failed.' }
    if (Test-Container) {
        $published = Get-PublishedPort
        if ($published) { $script:Port = $published }
        Docker stop $Name | Out-Null
        & docker rm $Name | Out-Null
    }
    New-Container
    Wait-Healthy
    Write-Host "fitcher is upgraded and running at $(Get-Url)"
}

function Invoke-Backup($Rest) {
    Assert-Docker
    if (-not (Test-Running)) { Fail "fitcher must be running to back it up. Run 'fitcher start'." }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    & docker exec $Name fitcher backup --output "/data/backups/$stamp" @Rest
    if ($LASTEXITCODE -ne 0) { Fail 'The backup failed.' }
    & docker cp "${Name}:/data/backups/$stamp.tar.gz" ".\fitcher-backup-$stamp.tar.gz"
    Write-Host "Backup written to .\fitcher-backup-$stamp.tar.gz"
}

function Invoke-Job($Rest) {
    Assert-Docker
    if (-not (Test-Running)) { Fail "fitcher must be running. Run 'fitcher start'." }
    & docker exec $Name fitcher @Rest
    exit $LASTEXITCODE
}

function Invoke-Remove($Rest) {
    Assert-Docker
    if (Test-Container) {
        & docker rm -f $Name | Out-Null
        Write-Host 'Removed the fitcher container.'
    }
    if ($Rest -contains '--delete-data') {
        $answer = Read-Host "This permanently deletes every source, conversation and key in '$Volume'. Type the volume name to confirm"
        if ($answer -ne $Volume) { Fail 'Not confirmed. The data was kept.' }
        & docker volume rm $Volume | Out-Null
        Write-Host "Deleted the '$Volume' volume."
    } else {
        Write-Host "Your data stays in the '$Volume' volume. Add --delete-data to delete it too."
    }
}

function Invoke-Open {
    Assert-Docker
    if (-not (Test-Running)) { Invoke-Start }
    Start-Process (Get-Url)
}

function Show-Help {
    @"
Usage: fitcher <command>

Commands:
  start               Start fitcher, downloading it on the first run
  stop                Stop fitcher; your data is kept
  open                Open fitcher in the browser
  status              Show whether fitcher runs, its address and its volume
  logs                Follow the logs
  upgrade             Download the latest image and restart on the same data
  backup [options]    Save the data to .\fitcher-backup-<time>.tar.gz
  job <name> [args]   Run a job inside the container, such as 'migrate'
  remove              Remove the container and keep the data
  remove --delete-data  Also delete the data volume, after asking
  help                Show this text

Settings (environment variables):
  FITCHER_PORT        Port on this computer, default 3000 (read when the container is created)
  FITCHER_IMAGE       Image to run, default ghcr.io/nguyenminh1301/fitcher
  FITCHER_VOLUME      Docker volume for the data, default fitcher-data
  FITCHER_CONTAINER   Container name, default fitcher
"@ | Write-Host
}

$Command = if ($args.Count -gt 0) { $args[0] } else { 'help' }
$Rest = if ($args.Count -gt 1) { @($args[1..($args.Count - 1)]) } else { @() }

switch ($Command) {
    { $_ -in 'start', 'up' } { Invoke-Start }
    { $_ -in 'stop', 'down' } { Invoke-Stop }
    'open' { Invoke-Open }
    { $_ -in 'status', 'ps' } { Invoke-Status }
    'logs' { Invoke-Logs }
    { $_ -in 'upgrade', 'update' } { Invoke-Upgrade }
    'backup' { Invoke-Backup $Rest }
    'job' { Invoke-Job $Rest }
    { $_ -in 'remove', 'rm', 'uninstall' } { Invoke-Remove $Rest }
    { $_ -in 'help', '-h', '--help' } { Show-Help }
    default { [Console]::Error.WriteLine("fitcher: unknown command '$Command'"); Show-Help; exit 2 }
}
