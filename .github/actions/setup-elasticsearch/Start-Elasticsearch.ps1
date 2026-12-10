# Install Docker containers using "docker compose".
New-Item -ItemType Directory -Path Elasticsearch
Set-Location Elasticsearch
Copy-Item (Join-Path $PSScriptRoot docker-compose.yml) .
docker info --format 'Docker version {{.ServerVersion}}; kernel {{.KernelVersion}}; security options {{json .SecurityOptions}}'
docker compose up --wait
docker compose start

# Test server status.
function Test-Elasticsearch()
{
    try
    {
        $result = Invoke-WebRequest http://127.0.0.1:9200/
        Write-Output $result
        return $true
    }
    catch
    {
        $script:lastElasticsearchError = $PSItem.Exception.Message
        return $false
    }
}

for ($i = 0; $i -lt 20; $i += 1)
{
    if (Test-Elasticsearch)
    {
        Write-Output ok
        exit 0
    }
    else
    {
        Write-Output 'Wait a few seconds!'
        Start-Sleep -Seconds 3
    }
}

Write-Output "Last Elasticsearch readiness error: $script:lastElasticsearchError"
docker compose ps --all
docker inspect --format 'Name={{.Name}} AppArmor={{.AppArmorProfile}} SecurityOpt={{json .HostConfig.SecurityOpt}} CapAdd={{json .HostConfig.CapAdd}} CapDrop={{json .HostConfig.CapDrop}}' es01 es02
docker version
sudo journalctl --dmesg --since '-10 minutes' --no-pager --lines 50 --grep 'apparmor|DENIED|SECCOMP'
docker compose logs --tail 100
Write-Output "::error::Couldn't start up the Elasticsearch Docker container within the allotted time frame."
exit 1
