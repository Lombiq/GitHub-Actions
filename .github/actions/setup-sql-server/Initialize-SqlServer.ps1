param (
    [string]$WindowsSqlServerExpressVersion = '2022.16.0.1000',
    [string]$LinuxSqlServerVersion = '2022'
)

if ($Env:RUNNER_OS -eq 'Windows')
{
    choco install sql-server-express --version=$WindowsSqlServerExpressVersion --no-progress
}
else
{
    # Larger runners can resolve their hostname to a different IP, which can prevent SQL Server from starting.
    $runnerRoute = ip -o -4 route get 1.1.1.1
    if ($LASTEXITCODE -ne 0 -or $runnerRoute -notmatch '\bsrc\s+(?<address>\d+\.\d+\.\d+\.\d+)')
    {
        throw "Couldn't determine the runner's IPv4 address from its default route."
    }
    $runnerIpAddress = $Matches.address

    $runnerHostNames = @((hostname -f).Trim(), (hostname -s).Trim()) |
        Where-Object { -not [string]::IsNullOrWhiteSpace($PSItem) } |
        Select-Object -Unique
    if (-not $runnerHostNames)
    {
        throw "Couldn't determine the runner's hostnames."
    }

    "$runnerIpAddress $($runnerHostNames -join ' ')" | sudo tee -a /etc/hosts
    if ($LASTEXITCODE -ne 0)
    {
        throw "Couldn't add the runner's hostnames to /etc/hosts."
    }

    $containerName = 'uitt-sqlserver'
    $sqlServerLink = "mcr.microsoft.com/mssql/server:$LinuxSqlServerVersion-latest"

    $dockerRunSwitches = @(
        '--name', $containerName
        '--env', 'ACCEPT_EULA=Y'
        '--env', 'SA_PASSWORD=Password1!'
        '--publish', '1433:1433'
        '--detach', $sqlServerLink
    )

    docker pull $sqlServerLink &&
    docker run @dockerRunSwitches &&
    docker exec --user 0 $containerName bash -c 'mkdir /data; chmod 777 /data --recursive; chown mssql:root /data'
}
