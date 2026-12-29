# ============================================================================
# lumen-customize.ps1
# Reaplica toda la personalizacion de "Lumen TV" sobre el codigo del fork.
#
# Uso: ejecuta esto DESPUES de actualizar desde upstream:
#     git fetch upstream
#     git merge upstream/dev        # si hay conflictos en los archivos listados, resuivelos
#     .\lumen-customize.ps1
#
# Es IDEMPOTENTE: si un cambio ya esta aplicado, no hace nada y lo avisa.
# Ajusta los archivos "puntos de anclaje"; el resto del repositorio se mantiene.
#
# Que reaplica:
#   1. app_name -> Lumen
#   2. applicationId -> com.lumen.tv / com.lumen.app
#   3. Addons por defecto -> AIOStreams + AioMetadata
#   4. Flags (full flavor): plugins, trailers, apoyo, soporte -> off
#   5. Secciones de ajustes ocultas: Ver en grupo, Seguimiento, Depuracion
#   6. Hub de integraciones: solo queda TMDB (quita debrid/usenet/mdblist/animeskip)
# ============================================================================

$ErrorActionPreference = "Stop"
$root = $PSScriptRoot

$p = @{
    Strings  = Join-Path $root "app\src\main\res\values\strings.xml"
    Gradle   = Join-Path $root "app\build.gradle.kts"
    Addon    = Join-Path $root "app\src\main\java\com\nuvio\tv\data\local\AddonPreferences.kt"
    Policy   = Join-Path $root "app\src\full\java\com\nuvio\tv\core\build\AppFeaturePolicy.kt"
    Settings = Join-Path $root "app\src\main\java\com\nuvio\tv\ui\screens\settings\SettingsScreen.kt"
    Catalog  = Join-Path $root "app\src\main\java\com\nuvio\tv\ui\screens\settings\SettingsCatalog.kt"
}

foreach ($f in $p.Values) {
    if (-not (Test-Path $f)) { throw "No encuentro $f (ruta equivocada o el archivo cambio)." }
}

# Escribe sin BOM (los .kts/.kt no deben llevar BOM)
function Write-NoBom([string]$Path, [string]$Content) {
    [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

# Sustitucion simple de texto (idempotente). Si $From no existe, avisa "ya aplicado".
function Apply([string]$Path, [string]$From, [string]$To, [string]$Label) {
    $c = [System.IO.File]::ReadAllText($Path)
    if ($c.Contains($From)) {
        Write-NoBom $Path ($c.Replace($From, $To))
        Write-Host "  [cambiado] $Label"
    } else {
        Write-Host "  [ok] $Label (ya aplicado)"
    }
}

# Elimina una fila del hub de integraciones por su key (idempotente).
# Funciona por indice de linea: localiza la linea de item(key=...) y borra hasta su llave
# de cierre (la primera linea que sea "}" al mismo nivel de sangria), de modo que no se
# rompa con las llaves internas del if/else.
function Remove-HubRow([string]$Path, [string]$Key) {
    $raw = [System.IO.File]::ReadAllText($Path)
    if ($raw -notmatch ('"integration_hub_' + $Key + '"')) {
        Write-Host "  [ok] hub row '$Key' ya eliminada"
        return
    }
    $lines = $raw -split "`n"
    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match ('"integration_hub_' + $Key + '"')) { $start = $i; break }
    }
    if ($start -lt 0) { Write-Warning "  [atencion] '$Key': key nomencionado, revisa a mano"; return }
    $indent = $lines[$start].Length - $lines[$start].TrimStart(' ', "`t").Length
    $end = -1
    for ($j = $start + 1; $j -lt $lines.Count; $j++) {
        $ind = $lines[$j].Length - $lines[$j].TrimStart(' ', "`t").Length
        if ($lines[$j].Trim() -eq '}' -and $ind -eq $indent) { $end = $j; break }
    }
    if ($end -lt 0) { Write-Warning "  [atencion] '$Key': no encontre el cierre de la fila, revisa a mano"; return }
    $kept = @()
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($i -ge $start -and $i -le $end) { continue }
        $kept += $lines[$i]
    }
    Write-NoBom $Path (($kept -join "`n"))
    Write-Host "  [cambiado] fila '$Key' eliminada del hub"
}

Write-Host "`nLumen: reaplicando personalizacion..."

# 1) Nombre de la app
Apply $p.Strings '<string name="app_name">Nuvio</string>' '<string name="app_name">Lumen</string>' "app_name -> Lumen"

# 2) applicationId
Apply $p.Gradle 'applicationId = "com.nuvio.tv"'  'applicationId = "com.lumen.tv"'  "applicationId -> com.lumen.tv"
Apply $p.Gradle 'applicationId = "com.nuvio.app"' 'applicationId = "com.lumen.app"' "applicationId -> com.lumen.app"

# 3) Addons por defecto -> AIOStreams + AioMetadata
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
    Write-Warning "  [atencion] no encontre el bloque de getDefaultAddons() en AddonPreferences.kt. Revísalo a mano."
}

# 4) Flags del flavor full -> desactivar plugins, trailers y apoyo (actualizaciones se quedan)
Apply $p.Policy 'val pluginsEnabled: Boolean = true'                  'val pluginsEnabled: Boolean = false'                  "plugins -> off"
Apply $p.Policy 'val inAppTrailerPlaybackEnabled: Boolean = true'     'val inAppTrailerPlaybackEnabled: Boolean = false'    "trailers internos -> off"
Apply $p.Policy 'val youTubeTrailerPlaybackEnabled: Boolean = true'   'val youTubeTrailerPlaybackEnabled: Boolean = false'  "trailers externos (YouTube) -> off"
Apply $p.Policy 'val externalTrailerPlaybackEnabled: Boolean = true'  'val externalTrailerPlaybackEnabled: Boolean = false' "trailers externos -> off"
Apply $p.Policy 'val supportNuvioEnabled: Boolean = true'            'val supportNuvioEnabled: Boolean = false'            "apoyo/donaciones -> off"

# 5) Secciones de ajustes ocultas: Ver en grupo, Seguimiento y Depuracion
Apply $p.Catalog @'
        SettingsCategory.WATCH_PARTY -> isWatchPartyAvailable
        SettingsCategory.DEBUG -> isDebugBuild && !isEssentialMode
        SettingsCategory.EXPERIENCE -> false
'@ @'
        SettingsCategory.WATCH_PARTY,
        SettingsCategory.TRACKING,
        SettingsCategory.DEBUG,
        SettingsCategory.EXPERIENCE -> false
'@ "ocultar Ver en grupo / Seguimiento / Depuración"

# 6) Hub de integraciones: solo TMDB. Quitamos el resto.
foreach ($k in @("debrid", "usenet", "mdblist", "animeskip")) {
    Remove-HubRow $p.Settings $k
}
# El foco por defecto del hub debe apuntar a TMDB (la unica que queda)
Apply $p.Settings '} ?: IntegrationSettingsSection.Debrid' '} ?: IntegrationSettingsSection.Tmdb' "foco por defecto del hub -> TMDB"

Write-Host ""
Write-Host "Personalizacion de Lumen reaplicada. Revisa con:  git diff"
