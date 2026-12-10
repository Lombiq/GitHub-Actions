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
    $runnerIpAddress = (ip -o -4 addr show eth0 | Select-String -Pattern '\binet\s+(?<address>[^/]+)').Matches.Groups['address'].Value
    if ([string]::IsNullOrWhiteSpace($runnerIpAddress))
    {
        throw "Couldn't determine the runner's eth0 IPv4 address."
    }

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
