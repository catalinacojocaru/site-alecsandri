# Pornește un server local ca să vezi site-ul în browser, exact cum va arăta pe internet.
#   powershell -ExecutionPolicy Bypass -File scripturi\porneste-server.ps1
# Apoi deschide http://localhost:8080 . Oprești serverul cu Ctrl+C.

param([int]$Port = 0)
if ($Port -le 0) { if ($env:PORT) { $Port = [int]$env:PORT } else { $Port = 8080 } }

$root = Join-Path (Split-Path -Parent $PSScriptRoot) 'site'
if (-not (Test-Path (Join-Path $root 'index.html'))) { Write-Host 'Nu găsesc site-ul. Rulează întâi scripturi\construieste-site.ps1'; exit 1 }

$types = @{
  '.html' = 'text/html; charset=utf-8'; '.css' = 'text/css; charset=utf-8'; '.js' = 'application/javascript; charset=utf-8'
  '.json' = 'application/json; charset=utf-8'; '.xml' = 'application/xml; charset=utf-8'; '.txt' = 'text/plain; charset=utf-8'
  '.svg' = 'image/svg+xml'; '.jpg' = 'image/jpeg'; '.jpeg' = 'image/jpeg'; '.png' = 'image/png'; '.gif' = 'image/gif'; '.webp' = 'image/webp'; '.ico' = 'image/x-icon'
  '.pdf' = 'application/pdf'; '.mp4' = 'video/mp4'; '.mp3' = 'audio/mpeg'; '.doc' = 'application/msword'
  '.docx' = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'; '.rar' = 'application/vnd.rar'; '.zip' = 'application/zip'
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
try { $listener.Start() }
catch {
  Write-Host "Portul $Port este deja folosit: probabil serverul rulează deja în altă fereastră."
  Write-Host "Deschide direct http://localhost:$Port/ sau pornește pe alt port: scripturi\porneste-server.ps1 -Port 8081"
  exit 1
}
Write-Host "Site-ul rulează la http://localhost:$Port/  (Ctrl+C ca să oprești)"

function Send($ctx, [int]$code, [string]$file, [string]$type) {
  $res = $ctx.Response
  $res.StatusCode = $code
  $res.ContentType = $type
  $fs = $null
  try {
    # FileShare.ReadWrite + Delete: serverul nu blochează fișierele cât timp reconstruiești site-ul
    $fs = New-Object IO.FileStream($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    $res.ContentLength64 = $fs.Length
    $fs.CopyTo($res.OutputStream)
  } catch {} finally {
    if ($fs) { $fs.Dispose() }
    try { $res.OutputStream.Close() } catch {}
  }
}

try {
  while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    try {
      $path = [uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath)
      $local = Join-Path $root ($path.TrimStart('/').Replace('/', '\'))
      $full = [IO.Path]::GetFullPath($local)
      if (-not $full.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { $ctx.Response.StatusCode = 403; $ctx.Response.Close(); continue }
      if ([IO.Directory]::Exists($full)) {
        if (-not $path.EndsWith('/')) {
          $ctx.Response.StatusCode = 301
          $ctx.Response.RedirectLocation = $ctx.Request.Url.AbsolutePath + '/' + $ctx.Request.Url.Query
          $ctx.Response.Close(); continue
        }
        $full = Join-Path $full 'index.html'
      }
      if ([IO.File]::Exists($full)) {
        $ext = [IO.Path]::GetExtension($full).ToLowerInvariant()
        $type = $types[$ext]; if (-not $type) { $type = 'application/octet-stream' }
        Send $ctx 200 $full $type
      } else {
        Send $ctx 404 (Join-Path $root '404.html') 'text/html; charset=utf-8'
      }
      Write-Host ('{0} {1}' -f $ctx.Response.StatusCode, $path)
    } catch { try { $ctx.Response.StatusCode = 500; $ctx.Response.Close() } catch {} }
  }
} finally { $listener.Stop() }
