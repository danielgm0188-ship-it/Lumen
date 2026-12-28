# ============================================================================
# lumen-customize.ps1
# Reaplica la personalización de "Lumen TV" sobre el código del fork.
#
# Uso: ejecuta esto DESPUES de actualizar desde upstream:
#     git fetch upstream
#     git merge upstream/dev      # si hay conflictos en los 5 archivos, resuélvelos
#     .\lumen-customize.ps1
#
# Es IDEMPOTENTE: si los cambios ya están aplicados, no hace nada y lo avisa.
# Solo toca los 5 archivos que se personalizan. No borras nada del resto.
# ============================================================================

$ErrorActionPreference = "Stop"
$root = $PSScriptRoot

$p = @{
    Strings  = Join-Path $root "app\src\main\res\values\strings.xml"
    Gradle   = Join-Path $root "app\build.gradle.kts"
    Addon    = Join-Path $root "app\src\main\java\com\nuvio\tv\data\local\AddonPreferences.kt"
    Policy   = Join-Path $root "app\src\full\java\com\nuvio\tv\core\build\AppFeaturePolicy.kt"
    Settings = Join-Path $root "app\src\main\java\com\nuvio\tv\ui\screens\settings\SettingsScreen.kt"
}

foreach ($f in $p.Values) {
    if (-not (Test-Path $f)) { throw "No encuentro $f (¿ruta equivocada o el archivo cambió?)" }
}

# Escribe sin BOM (los archivos .kts/.kt no deben llevar BOM)
function Write-NoBom([string]$Path, [string]$Content) {
    [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

function Apply([string]$Path, [string]$From, [string]$To, [string]$Label) {
    $c = [System.IO.File]::ReadAllText($Path)
    if ($c.Contains($From)) {
        Write-NoBom $Path ($c.Replace($From, $To))
        Write-Host "  [cambiado] $Label"
    } else {
        Write-Host "  [ok] $Label (ya aplicado)"
    }
}

# 1) Nombre de la app: Nuvio -> Lumen
Apply $p.Strings `
    '<string name="app_name">Nuvio</string>' `
    '<string name="app_name">Lumen</string>' `
    "app_name -> Lumen"

# 2) applicationId -> com.lumen.*
Apply $p.Gradle 'applicationId = "com.nuvio.tv"' 'applicationId = "com.lumen.tv"' "applicationId -> com.lumen.tv"
Apply $p.Gradle 'applicationId = "com.nuvio.app"' 'applicationId = "com.lumen.app"' "applicationId -> com.lumen.app"

# 3) Siembra de AIOStreams + AioMetadata (reemplaza el set de por defecto de Stremio)
$AIO_STREAMS = "https://aiostreams.filologoscr.com/stremio/65641e39-3581-47e1-a901-5124a90bc1bc/eyJpIjoiWjJpL09LSlFkUGl3L3BqZTkxdz09IiwiZSI6InFlRXNkTEM5UlBVdGc0K09UKzMrTWc9PSIsInQiOiJhIn0"
$AIO_META    = "https://aiometadata.filologoscr.com/stremio/d8cbe516-aabe-4f91-bbd1-d2cfc2cf5809"
$defaultBlock = @"
    private fun getDefaultAddons(): Set<String> = setOf(
        "https://v3-cinemeta.strem.io",
        "https://opensubtitles-v3.strem.io"
    )
"@
$lumenBlock = @"
    private fun getDefaultAddons(): Set<String> = setOf(
        "$AIO_STREAMS",
        "$AIO_META"
    )
"@
$c = [System.IO.File]::ReadAllText($p.Addon)
if ($c.Contains($defaultBlock)) {
    Write-NoBom $p.Addon ($c.Replace($defaultBlock, $lumenBlock))
    Write-Host "  [cambiado] addons por defecto -> AIOStreams + AioMetadata"
} elseif ($c.Contains($AIO_STREAMS) -and $c.Contains($AIO_META)) {
    Write-Host "  [ok] addons por defecto -> AIOStreams + AioMetadata (ya aplicado)"
} else {
    Write-Warning "  [atencion] no encontré el bloque de getDefaultAddons() esperado en AddonPreferences.kt. Revisa a mano."
}

# 4) Desactivar Sponsors/donaciones (flavor full)
Apply $p.Policy `
    'val supportNuvioEnabled: Boolean = true' `
    'val supportNuvioEnabled: Boolean = false' `
    "supportNuvioEnabled -> false (sin sponsors)"

# 5) Quitar la fila de Debrid del hub de integraciones
$debridRow = @"
                            item(key = "integration_hub_debrid") {
                                SettingsActionRow(
                                    title = stringResource(R.string.debrid_title),
                                    subtitle = stringResource(R.string.settings_debrid_subtitle),
                                    leadingIcon = Icons.Default.CloudDownload,
                                    onClick = { onSelectSection(IntegrationSettingsSection.Debrid) },
                                    modifier = if (hubEntryTargetSection == IntegrationSettingsSection.Debrid) {
                                        Modifier.focusRequester(hubEntryFocusRequester)
                                    } else {
                                        Modifier
                                    }
                                )
                            }
                            item(key = "integration_hub_usenet") {
"@
$noDebrid = '                            item(key = "integration_hub_usenet") {'
$c = [System.IO.File]::ReadAllText($p.Settings)
if ($c.Contains($debridRow)) {
    Write-NoBom $p.Settings ($c.Replace($debridRow, $noDebrid))
    Write-Host "  [cambiado] fila de Debrid quitada del hub"
} elseif (-not $c.Contains('"integration_hub_debrid"')) {
    Write-Host "  [ok] Debrid ya no está en el hub (aplicado)"
} else {
    Write-Warning "  [atencion] la fila de Debrid cambió de forma; revísala a mano en SettingsScreen.kt."
}

# Foco por defecto del hub: si el upstream lo devolvió a Debrid, pasa a Usenet
Apply $p.Settings `
    '} ?: IntegrationSettingsSection.Debrid' `
    '} ?: IntegrationSettingsSection.Usenet' `
    "foco por defecto del hub -> Usenet"

Write-Host ""
Write-Host "Personalización de Lumen reaplicada. Revisa con:  git diff"
