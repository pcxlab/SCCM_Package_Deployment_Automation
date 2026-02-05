function New-Package {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$PackageName,

        [Parameter(Mandatory)]
        [string]$Version,

        [Parameter(Mandatory)]
        [string]$SourcePath,

        [Parameter(Mandatory)]
        [string]$InstallCommandLine,

        [string]$UninstallCommandLine,

        [string]$Manufacturer = "Unknown",

        [int]$DiskSpaceGB = 5,

        [int]$EstimatedRuntimeMinutes = 20,

        [ValidateSet("Pilot","Production")]
        [string]$DeploymentType = "Pilot",

        [string]$PilotIncludeCollection = "MPHAPPS Deployment Test Systems - All Locations",

        [string]$ProductionLimitingCollection = "All Windows Workstation or Professional Systems",

        [string]$DistributionPointGroup = "Mphasis & DR - Distribution Point of Application Pacakge Deployment",

        [string]$LogPath = "C:\Logs\SCCM"
    )

    # Ensure log folder exists
    if (-not (Test-Path $LogPath)) {
        New-Item -Path $LogPath -ItemType Directory -Force | Out-Null
    }

    $LogFile = Join-Path $LogPath "$($PackageName.Replace(' ','_')).log"

    function Write-Log {
        param ([string]$Message)
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        "$timestamp : $Message" | Tee-Object -FilePath $LogFile -Append
    }

    $InstallProgramName   = "$PackageName-Install"
    $UninstallProgramName = "$PackageName-Uninstall"
    $CollectionName       = "$PackageName-$DeploymentType"

    Write-Log "===== Starting package deployment ====="
    Write-Log "PackageName: $PackageName"
    Write-Log "DeploymentType: $DeploymentType"

    # Create Package
    if (-not (Get-CMPackage -Name $PackageName -ErrorAction SilentlyContinue)) {
        Write-Log "Creating package"
        New-CMPackage `
            -Name $PackageName `
            -Description $PackageName `
            -Manufacturer $Manufacturer `
            -Version $Version `
            -Path $SourcePath
    } else {
        Write-Log "Package already exists"
    }

    # Install Program
    if (-not (Get-CMProgram -PackageName $PackageName -ProgramName $InstallProgramName -ErrorAction SilentlyContinue)) {
        Write-Log "Creating install program"
        New-CMProgram `
            -PackageName $PackageName `
            -StandardProgramName $InstallProgramName `
            -DiskSpaceRequirement $DiskSpaceGB `
            -DiskSpaceUnit GB `
            -Duration $EstimatedRuntimeMinutes `
            -RunType Normal `
            -ProgramRunType WhetherOrNotUserIsLoggedOn `
            -RunMode RunWithAdministrativeRights `
            -UserInteraction 0 `
            -CommandLine $InstallCommandLine
    }

    # Uninstall Program (optional)
    if ($UninstallCommandLine) {
        if (-not (Get-CMProgram -PackageName $PackageName -ProgramName $UninstallProgramName -ErrorAction SilentlyContinue)) {
            Write-Log "Creating uninstall program"
            New-CMProgram `
                -PackageName $PackageName `
                -StandardProgramName $UninstallProgramName `
                -RunType Normal `
                -ProgramRunType WhetherOrNotUserIsLoggedOn `
                -RunMode RunWithAdministrativeRights `
                -UserInteraction 0 `
                -CommandLine $UninstallCommandLine
        }
    }

    # Create Collection
    if (-not (Get-CMDeviceCollection -Name $CollectionName -ErrorAction SilentlyContinue)) {
        Write-Log "Creating device collection"
        New-CMDeviceCollection `
            -Name $CollectionName `
            -LimitingCollectionName $ProductionLimitingCollection
    }

    # Pilot vs Production logic
    if ($DeploymentType -eq "Pilot") {
        Write-Log "Adding pilot include rule"
        Add-CMDeviceCollectionIncludeMembershipRule `
            -CollectionName $CollectionName `
            -IncludeCollectionName $PilotIncludeCollection
    }

    # Distribute Content
    Write-Log "Starting content distribution"
    Start-CMContentDistribution `
        -PackageName $PackageName `
        -DistributionPointGroupName $DistributionPointGroup

    # Deploy
    Write-Log "Creating deployment"
    New-CMPackageDeployment `
        -PackageName $PackageName `
        -StandardProgram `
        -StandardProgramName $InstallProgramName `
        -CollectionName $CollectionName `
        -ScheduleEvent AsSoonAsPossible `
        -RerunBehavior RerunIfFailedPreviousAttempt `
        -SystemRestart 0 `
        -FastNetworkOption DownloadContentFromDistributionPointAndRunLocally `
        -SlowNetworkOption DownloadContentFromDistributionPointAndLocally

    Write-Log "===== Deployment completed successfully ====="
}
