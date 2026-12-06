# Transformă copia site-ului vechi (continut-original) în fișierele editabile din continut\pagini.
# Se rulează o singură dată. Dacă îl rulezi din nou, rescrie fișierele din continut\pagini.
#   powershell -ExecutionPolicy Bypass -File scripturi\importa-continut.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$orig = Join-Path $root 'continut-original'
$dest = Join-Path $root 'continut\pagini'
$utf8 = New-Object System.Text.UTF8Encoding($false)

New-Item -ItemType Directory -Force $dest | Out-Null
$data = [IO.File]::ReadAllText((Join-Path $orig 'continut.json'), $utf8) | ConvertFrom-Json

# data și ora exactă a fiecărui articol, din listele de categorii
$whenByPath = @{}
$imageByPath = @{}
foreach ($l in ($data | Where-Object type -eq 'listing')) {
  foreach ($it in $l.items) {
    if ($it.datetime -and -not $whenByPath.ContainsKey($it.path)) { $whenByPath[$it.path] = ([datetimeoffset]::Parse($it.datetime)).ToString('yyyy-MM-dd HH:mm') }
    if ($it.image -and -not $imageByPath.ContainsKey($it.path)) { $imageByPath[$it.path] = $it.image }
  }
}

$months = @{ ianuarie=1; februarie=2; martie=3; aprilie=4; mai=5; iunie=6; iulie=7; august=8; septembrie=9; octombrie=10; noiembrie=11; decembrie=12 }
function Convert-RoDate([string]$s) {
  $m = [regex]::Match($s, '(\d{1,2})\s+(\p{L}+)\s+(\d{4})')
  if (-not $m.Success) { return '' }
  $mo = $months[$m.Groups[2].Value.ToLower()]
  if (-not $mo) { return '' }
  return ('{0:D4}-{1:D2}-{2:D2} 12:00' -f [int]$m.Groups[3].Value, $mo, [int]$m.Groups[1].Value)
}

function OneLine([string]$s) { if (-not $s) { return '' }; return ([regex]::Replace($s, '\s+', ' ')).Trim() }
function Decode([string]$s) { return (OneLine ([Net.WebUtility]::HtmlDecode(([regex]::Replace($s, '<[^>]+>', ' '))))) }

# conținutul unui <div> cu tot cu div-urile din interior
function Get-InnerDiv([string]$html, [int]$openIdx) {
  $start = $html.IndexOf('>', $openIdx) + 1
  $depth = 1; $pos = $start
  $rx = New-Object regex '<div\b|</div>'
  while ($depth -gt 0) {
    $m = $rx.Match($html, $pos)
    if (-not $m.Success) { return $html.Substring($start) }
    if ($m.Value -eq '</div>') { $depth-- } else { $depth++ }
    $pos = $m.Index + $m.Length
    if ($depth -eq 0) { return $html.Substring($start, $m.Index - $start) }
  }
}

function Clean-Body([string]$b) {
  if (-not $b) { return '' }
  # linkurile absolute către site-ul vechi devin relative
  $b = [regex]::Replace($b, '(href|src)="https?://(www\.)?cnvais\.ro/', '$1="/')
  $b = [regex]::Replace($b, '(href|src)="https?://(www\.)?cnvais\.ro"', '$1="/"')
  # păstrăm doar clasele de aliniere; restul sunt resturi din Word/Facebook
  $b = [regex]::Replace($b, '\sclass="([^"]*)"', {
    param($m)
    $keep = @($m.Groups[1].Value -split '\s+' | Where-Object { $_ -match '^(text-align-(left|right|center|justify)|align-(left|right|center))$' })
    if ($keep.Count) { ' class="' + ($keep -join ' ') + '"' } else { '' }
  })
  $b = [regex]::Replace($b, '\s(dir|lang|data-[a-z-]+|id)="[^"]*"', '')
  $b = [regex]::Replace($b, '<span>(.*?)</span>', '$1', 'Singleline')
  $b = [regex]::Replace($b, '<span>(.*?)</span>', '$1', 'Singleline')
  return $b.Trim()
}

$count = 0
$pages = @($data | Where-Object { $_.type -eq 'node' })
# două pagini simple pe care copia le-a marcat ca liste
foreach ($p in '/contact', '/politica-de-confidentialitate') {
  $r = $data | Where-Object path -eq $p
  $raw = [IO.File]::ReadAllText((Join-Path $orig ('html\' + $p.TrimStart('/') + '.html')), $utf8)
  $i = $raw.IndexOf('field--name-body')
  $i = $raw.LastIndexOf('<div', $i)
  $body = Get-InnerDiv $raw $i
  $pages += [pscustomobject]@{ type = 'node'; path = $p; title = $r.title; date = ''; categories = @(); fields = $null; gallery = @(); body = $body; sapou = ''; metaDescription = $r.metaDescription }
}

$genericCount = @{}
foreach ($r in $pages) {
  $slug = $r.path.TrimStart('/')
  $lines = New-Object System.Collections.Generic.List[string]
  $lines.Add('---')
  $lines.Add('titlu: ' + (OneLine ([Net.WebUtility]::HtmlDecode($r.title))))
  $lines.Add('adresa: ' + $r.path)
  $when = $whenByPath[$r.path]
  if (-not $when) { $when = Convert-RoDate $r.date }
  if ($when) { $lines.Add('data: ' + $when) }
  $cats = @($r.categories | ForEach-Object { $_.name } | Where-Object { $_ })
  if ($cats.Count) { $lines.Add('categorii: ' + ($cats -join ', ')) }
  $tags = @()
  if ($r.fields -and $r.fields.'field-tags') { $tags = @([regex]::Matches($r.fields.'field-tags', '<a href="[^"]+"[^>]*>(.*?)</a>') | ForEach-Object { Decode $_.Groups[1].Value }) }
  if ($tags.Count) { $lines.Add('etichete: ' + ($tags -join ', ')) }
  $img = $imageByPath[$r.path]
  $gal = @($r.gallery | Where-Object { $_ })
  if (-not $img -and $gal.Count) { $img = $gal[0] }
  if ($img) { $lines.Add('imagine: ' + $img) }
  foreach ($g in $gal) { $lines.Add('galerie: ' + $g) }
  if ($r.fields -and $r.fields.'field-file') {
    foreach ($m in [regex]::Matches($r.fields.'field-file', '<a href="([^"]+)"[^>]*>(.*?)</a>', 'Singleline')) {
      $href = [regex]::Replace($m.Groups[1].Value, '^https?://(www\.)?cnvais\.ro', '')
      $lines.Add('atasament: ' + $href + ' | ' + (Decode $m.Groups[2].Value))
    }
  }
  $vids = @()
  foreach ($f in 'field-media-oembed-video', 'field-media') {
    if ($r.fields -and $r.fields.$f) {
      foreach ($m in [regex]::Matches(($r.fields.$f -join ' '), 'oembed\?url=([^&"]+)')) { $vids += [uri]::UnescapeDataString($m.Groups[1].Value) }
    }
  }
  foreach ($v in ($vids | Select-Object -Unique)) { $lines.Add('video: ' + $v) }
  if ($r.sapou) { $lines.Add('sapou: ' + (OneLine (Clean-Body $r.sapou))) }
  if ($r.metaDescription) { $lines.Add('descriere: ' + (OneLine ([Net.WebUtility]::HtmlDecode($r.metaDescription)))) }
  $lines.Add('---')
  $lines.Add((Clean-Body $r.body))
  [IO.File]::WriteAllText((Join-Path $dest ($slug + '.html')), ($lines -join "`r`n") + "`r`n", $utf8)
  $count++
  if ($img) { $k = [regex]::Replace([IO.Path]::GetFileNameWithoutExtension($img), '_\d+$', ''); $genericCount[$k] = 1 + [int]$genericCount[$k] }
}

"Pagini scrise: $count"
"Imagini folosite la cel puțin 3 articole (candidate pentru 'imaginiGenerice' din setari.json):"
$genericCount.GetEnumerator() | Where-Object { $_.Value -ge 3 } | Sort-Object Value -Descending | ForEach-Object { "  $($_.Key): $($_.Value)" }
