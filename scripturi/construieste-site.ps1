# Construiește site-ul static din folderul „continut” în folderul „site”.
#   powershell -ExecutionPolicy Bypass -File scripturi\construieste-site.ps1
# Opțiuni:
#   -FaraImagini   nu mai generează imaginile micșorate (mai rapid, dacă n-ai adăugat poze noi)
#   -FaraFisiere   nu mai leagă fișierele (PDF-uri, poze originale) în folderul site
#   -GitHub        varianta de previzualizare pentru GitHub Pages (o folosește .github\workflows\pagini.yml):
#                  GitHub Pages primește doar paginile și pozele micșorate (limita lor e 1 GB),
#                  documentele din fisiere-vechi se deschid de la adresa dată cu -FisiereDe,
#                  iar Google nu indexează copia
#   -Baza /nume    adresele încep cu /nume (pentru GitHub Pages: /site-alecsandri)
#   -FisiereDe url de unde se deschid documentele din fisiere-vechi în varianta -GitHub
#   -Iesire folder alt folder decât „site” pentru rezultat

param([switch]$FaraImagini, [switch]$FaraFisiere, [switch]$GitHub, [string]$Baza = '', [string]$FisiereDe = '', [string]$Iesire = '')

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$CDIR = Join-Path $root 'continut'
$OUT = Join-Path $root 'site'
if ($Iesire) { $OUT = [IO.Path]::GetFullPath($Iesire) }
$BAZA = $Baza.Trim().TrimEnd('/')
if ($BAZA -and -not $BAZA.StartsWith('/')) { $BAZA = '/' + $BAZA }
$TEMA = Join-Path $root 'tema'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$sw = [Diagnostics.Stopwatch]::StartNew()
function Say([string]$m) { Write-Host ('[{0,6:N1}s] {1}' -f $sw.Elapsed.TotalSeconds, $m) }
$WARN = New-Object System.Collections.Generic.List[string]
function Warn([string]$m) { $WARN.Add($m) }

function Read-Json([string]$name) { return ([IO.File]::ReadAllText((Join-Path $CDIR $name), $utf8) | ConvertFrom-Json) }
$SET = Read-Json 'setari.json'
$NAV = Read-Json 'navigare.json'
$CATDEF = Read-Json 'categorii.json'
$SITEURL = ([string]$SET.adresaSite).TrimEnd('/')
$PERPAGE = [int]$SET.articolePePagina
if ($PERPAGE -lt 4) { $PERPAGE = 12 }

# ---------------------------------------------------------------- utilitare
function Esc([string]$s) { if (-not $s) { return '' }; return $s.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;') }
function Norm([string]$s) {
  if (-not $s) { return '' }
  $n = $s.ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD)
  $sb = New-Object Text.StringBuilder
  foreach ($ch in $n.ToCharArray()) { if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne [Globalization.UnicodeCategory]::NonSpacingMark) { [void]$sb.Append($ch) } }
  return ([regex]::Replace($sb.ToString(), '\s+', ' ')).Trim()
}
function Slug([string]$s) { return ([regex]::Replace((Norm $s), '[^a-z0-9]+', '-')).Trim('-') }
function PlainText([string]$html) {
  if (-not $html) { return '' }
  $t = [regex]::Replace($html, '<(script|style)\b.*?</\1>', ' ', 'Singleline,IgnoreCase')
  $t = [regex]::Replace($t, '<[^>]+>', ' ')
  return ([regex]::Replace([Net.WebUtility]::HtmlDecode($t), '\s+', ' ')).Trim()
}
function Short([string]$s, [int]$n) { if ($s.Length -le $n) { return $s }; return $s.Substring(0, $n - 1).TrimEnd() + '…' }
function Articole([int]$n) {
  if ($n -eq 1) { return '1 articol' }
  $r = $n % 100
  if ($n -ge 20 -and ($r -eq 0 -or $r -ge 20)) { return "$n de articole" }
  return "$n articole"
}

$LUNI = @('', 'ianuarie', 'februarie', 'martie', 'aprilie', 'mai', 'iunie', 'iulie', 'august', 'septembrie', 'octombrie', 'noiembrie', 'decembrie')
$LUNI_SCURT = @('', 'ian', 'feb', 'mar', 'apr', 'mai', 'iun', 'iul', 'aug', 'sep', 'oct', 'noi', 'dec')
function DataLunga($d) { if (-not $d) { return '' }; return ('{0} {1} {2}' -f $d.Day, $LUNI[$d.Month], $d.Year) }
function AnScolar($d) { if ($d.Month -ge 9) { return '{0}-{1}' -f $d.Year, ($d.Year + 1) } else { return '{0}-{1}' -f ($d.Year - 1), $d.Year } }
function AnScolarText([string]$a) { return $a.Replace('-', '–') }
function Parse-Date([string]$s) {
  if (-not $s) { return $null }
  $s = $s.Trim()
  $d = [datetime]::MinValue
  $fmts = [string[]]@('yyyy-MM-dd HH:mm', 'yyyy-MM-dd H:mm', 'yyyy-MM-dd', 'dd.MM.yyyy HH:mm', 'dd.MM.yyyy', 'd.M.yyyy')
  if ([datetime]::TryParseExact($s, $fmts, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)) {
    if ($s.Length -le 10) { $d = $d.AddHours(12) }
    return $d
  }
  $m = [regex]::Match((Norm $s), '(\d{1,2})\s+([a-z]+)\s+(\d{4})')
  if ($m.Success) { $i = [array]::IndexOf($LUNI, $m.Groups[2].Value); if ($i -gt 0) { return New-Object DateTime ([int]$m.Groups[3].Value), $i, ([int]$m.Groups[1].Value), 12, 0, 0 } }
  return $null
}

# ---------------------------------------------------------------- iconițe
$ICON = @{
  calendar  = '<rect x="3.5" y="5" width="17" height="15" rx="2.5" fill="none" stroke="currentColor" stroke-width="1.7"/><path d="M3.5 10h17M8 3v4M16 3v4" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>'
  medalie   = '<circle cx="12" cy="9" r="5.5" fill="none" stroke="currentColor" stroke-width="1.7"/><path d="M8.5 13.5 7 21l5-2.5 5 2.5-1.5-7.5" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>'
  creion    = '<path d="M4 20h4L19.5 8.5a2.1 2.1 0 0 0-3-3L5 17v3zM14.5 7.5l3 3" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>'
  lista     = '<path d="M9.5 6H20M9.5 12H20M9.5 18H20M3.5 6l1.3 1.3L7.3 4.8M3.5 12l1.3 1.3 2.5-2.5M3.5 18l1.3 1.3 2.5-2.5" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>'
  scoala    = '<path d="M4 20V9l8-5 8 5v11M9 20v-6h6v6" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>'
  absolvire = '<path d="M2 9.5 12 4.5l10 5-10 5zM6 11.5v4.6c0 1.4 2.7 2.9 6 2.9s6-1.5 6-2.9v-4.6" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>'
  carte     = '<path d="M4 5.5A2.5 2.5 0 0 1 6.5 3H20v15H6.5A2.5 2.5 0 0 0 4 20.5zM4 20.5A2.5 2.5 0 0 0 6.5 21H20" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>'
  document  = '<path d="M7 3h7l5 5v13H7zM14 3v5h5M10 13h6M10 17h6" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>'
  fisier    = '<path d="M7 3h7l5 5v13H7zM14 3v5h5" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>'
  cauta     = '<circle cx="11" cy="11" r="6.5" fill="none" stroke="currentColor" stroke-width="2"/><path d="m16 16 4.5 4.5" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>'
  sageata   = '<path d="M5 12h14M13 6l6 6-6 6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
  jos       = '<path d="m6 9 6 6 6-6" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>'
  meniu     = '<path d="M4 7h16M4 12h16M4 17h16" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>'
  info      = '<circle cx="12" cy="12" r="9" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M12 11v6M12 7.5v.5" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>'
  pin       = '<path d="M12 21s-6.5-6.1-6.5-11A6.5 6.5 0 0 1 18.5 10c0 4.9-6.5 11-6.5 11z" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/><circle cx="12" cy="10" r="2.3" fill="none" stroke="currentColor" stroke-width="1.7"/>'
  telefon   = '<path d="M5 4h3.5l1.7 4.3-2.2 1.4a11 11 0 0 0 6.3 6.3l1.4-2.2L20 15.5V19a1.5 1.5 0 0 1-1.6 1.5A16.5 16.5 0 0 1 3.5 5.6 1.5 1.5 0 0 1 5 4z" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>'
  mail      = '<rect x="3" y="5.5" width="18" height="13" rx="2.5" fill="none" stroke="currentColor" stroke-width="1.7"/><path d="m4 7.5 8 6 8-6" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>'
  ceas      = '<circle cx="12" cy="12" r="8.5" fill="none" stroke="currentColor" stroke-width="1.7"/><path d="M12 7.5V12l3 2" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>'
  fax       = '<path d="M7 9V3.5h10V9M7 17H4.5V9h15v8H17M7 14h10v6.5H7z" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>'
}
function Icon([string]$name, [int]$size = 24) { return '<svg width="' + $size + '" height="' + $size + '" viewBox="0 0 24 24" aria-hidden="true">' + $ICON[$name] + '</svg>' }

# ---------------------------------------------------------------- fișiere încărcate (PDF-uri, poze)
# fisiere-vechi = documentele și pozele de pe site-ul vechi pe care le folosește site-ul nou
# (păstrează adresele vechi /sites/default/files/..., ca legăturile spre ele să meargă în continuare)
$FILE_ROOTS = @(
  @{ url = '/sites/default/files/'; dir = (Join-Path $root 'fisiere-vechi'); out = 'sites\default\files' },
  @{ url = '/fisiere/'; dir = (Join-Path $root 'fisiere'); out = 'fisiere' }
)
$FILES = @{}
foreach ($fr in $FILE_ROOTS) {
  if (-not (Test-Path $fr.dir)) { continue }
  foreach ($f in [IO.Directory]::EnumerateFiles($fr.dir, '*', [IO.SearchOption]::AllDirectories)) {
    if ([IO.Path]::GetFileName($f).StartsWith('.')) { continue }   # ex. .gitkeep
    $rel = $f.Substring($fr.dir.Length).TrimStart('\').Replace('\', '/')
    $FILES[$fr.url + $rel] = $f
  }
}
Say ("Fișiere încărcate găsite: {0}" -f $FILES.Count)
function UrlPath([string]$url) { return [uri]::UnescapeDataString((($url -split '[?#]')[0])) }
function LocalFile([string]$url) { if (-not $url) { return $null }; $u = UrlPath $url; if ($FILES.ContainsKey($u)) { return $FILES[$u] }; return $null }
function EncodePath([string]$rel) { return (($rel -split '/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/' }
# Git LFS: dacă fișierul n-a fost descărcat, pe disc e doar un „indicator” de câțiva octeți cu mărimea reală
$LFSINFO = @{}
function LfsSize([string]$local) {
  if ($LFSINFO.ContainsKey($local)) { return $LFSINFO[$local] }
  $r = -1
  $fi = New-Object IO.FileInfo $local
  if ($fi.Length -lt 300) {
    $t = [IO.File]::ReadAllText($local)
    $m = [regex]::Match($t, '^version https://git-lfs\.github\.com/spec/v1\s.*?\bsize (\d+)', 'Singleline')
    if ($m.Success) { $r = [long]$m.Groups[1].Value }
  }
  $LFSINFO[$local] = $r
  return $r
}

$SIZES = @{ card = 800; mare = 1600 }
$IMGJOBS = @{}
function Img([string]$url, [string]$size) {
  if (-not $url) { return '' }
  $local = LocalFile $url
  if (-not $local) { return $url }
  if ((LfsSize $local) -ge 0) { return $url }   # poza nu e descărcată: rămâne legătura spre original
  $ext = [IO.Path]::GetExtension($local).ToLowerInvariant()
  if ($ext -ne '.jpg' -and $ext -ne '.jpeg' -and $ext -ne '.png') { return $url }
  $u = UrlPath $url
  if ($u.StartsWith('/sites/default/files/')) { $rel = $u.Substring(21) } else { $rel = 'noi/' + $u.Substring(9) }
  if (-not $IMGJOBS.ContainsKey($local)) { $IMGJOBS[$local] = @{ rel = $rel; sizes = @{} } }
  $IMGJOBS[$local].sizes[$size] = $true
  return '/img/' + $size + '/' + (EncodePath $rel)
}
$GENERIC = @($SET.imaginiGenerice | ForEach-Object { $_.ToLowerInvariant() })
function IsGeneric([string]$url) {
  if (-not $url) { return $true }
  $b = ([regex]::Replace([IO.Path]::GetFileNameWithoutExtension((UrlPath $url)), '(_\d+)+$', '')).ToLowerInvariant()
  return ($GENERIC -contains $b)
}
function FileMeta([string]$href) {
  $ext = [IO.Path]::GetExtension((UrlPath $href)).TrimStart('.').ToUpperInvariant()
  $local = LocalFile $href
  $parts = @()
  if ($ext) { $parts += $ext }
  if ($local) {
    $len = LfsSize $local
    if ($len -lt 0) { $len = (New-Object IO.FileInfo $local).Length }
    if ($len -ge 1MB) { $parts += ('{0:N1} MB' -f ($len / 1MB)).Replace('.', ',') } else { $parts += ('{0:N0} KB' -f [Math]::Max(1, [Math]::Round($len / 1KB))) }
  }
  return ($parts -join ' · ')
}
function DocLink([string]$href, [string]$name, [string]$cls = 'doc') {
  if (-not $name) { $name = [IO.Path]::GetFileName((UrlPath $href)) }
  return '<a class="' + $cls + '" href="' + (Esc $href) + '"><span class="doc__icon">' + (Icon 'fisier' 22) + '</span><span class="doc__text"><span class="doc__name">' + (Esc $name) + '</span><span class="doc__meta">' + (Esc (FileMeta $href)) + '</span></span></a>'
}

# ---------------------------------------------------------------- text simplu (fișiere .md / .txt)
function Inline([string]$s) {
  $s = Esc $s
  $s = [regex]::Replace($s, '\[([^\]]+)\]\(([^)\s]+)\)', '<a href="$2">$1</a>')
  $s = [regex]::Replace($s, '(?<!href=")(?<!">)(https?://[^\s<]+[^\s<.,;:!?)])', '<a href="$1">$1</a>')
  $s = [regex]::Replace($s, '\*\*(.+?)\*\*', '<strong>$1</strong>')
  $s = [regex]::Replace($s, '(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])', '<em>$1</em>')
  return $s
}
function Convert-Simple([string]$t) {
  $out = New-Object Text.StringBuilder
  foreach ($b in [regex]::Split($t.Trim(), '\r?\n[ \t]*\r?\n')) {
    $b = $b.Trim()
    if (-not $b) { continue }
    $lines = @($b -split '\r?\n')
    if ($b.StartsWith('<')) { [void]$out.Append($b); continue }
    $hm = [regex]::Match($lines[0], '^(#{2,4})\s+(.*)$')
    if ($hm.Success -and $lines.Count -eq 1) { $l = $hm.Groups[1].Value.Length; [void]$out.Append("<h$l>" + (Inline $hm.Groups[2].Value) + "</h$l>"); continue }
    if (@($lines | Where-Object { $_ -notmatch '^\s*[-*•]\s+' }).Count -eq 0) {
      [void]$out.Append('<ul>' + (($lines | ForEach-Object { '<li>' + (Inline ($_ -replace '^\s*[-*•]\s+', '')) + '</li>' }) -join '') + '</ul>'); continue
    }
    if (@($lines | Where-Object { $_ -notmatch '^\s*\d+[.)]\s+' }).Count -eq 0) {
      [void]$out.Append('<ol>' + (($lines | ForEach-Object { '<li>' + (Inline ($_ -replace '^\s*\d+[.)]\s+', '')) + '</li>' }) -join '') + '</ol>'); continue
    }
    [void]$out.Append('<p>' + (($lines | ForEach-Object { Inline $_.Trim() }) -join '<br>') + '</p>')
  }
  return $out.ToString()
}

# ---------------------------------------------------------------- categorii
$CATS = @{}
$CATLIST = New-Object System.Collections.Generic.List[object]
foreach ($c in $CATDEF) {
  $o = [pscustomobject]@{ nume = $c.nume; adresa = $c.adresa; tip = $c.tip; eticheta = [bool]$c.eticheta; parinte = $c.parinte; descriere = $c.descriere; items = (New-Object System.Collections.Generic.List[object]) }
  $CATS[(Norm $c.nume)] = $o
  $CATLIST.Add($o)
}
$MAINCATS = @($CATLIST | Where-Object { $_.tip -eq 'articole' -and -not $_.eticheta })
$NOUTATI = [pscustomobject]@{ nume = 'Noutăți'; adresa = '/noutati'; tip = 'articole'; eticheta = $false; parinte = $null; descriere = 'Toate articolele publicate pe site, de la cel mai nou la cel mai vechi.'; items = (New-Object System.Collections.Generic.List[object]) }

# ---------------------------------------------------------------- citirea paginilor
function Read-Page([IO.FileInfo]$f) {
  $t = [IO.File]::ReadAllText($f.FullName, $utf8)
  if ($t.Length -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1) }
  $meta = @{}
  $gal = New-Object System.Collections.Generic.List[string]
  $att = New-Object System.Collections.Generic.List[object]
  $vid = New-Object System.Collections.Generic.List[string]
  $body = $t
  $m = [regex]::Match($t, '^\s*---[ \t]*\r?\n(.*?)\r?\n---[ \t]*(\r?\n|$)', 'Singleline')
  if ($m.Success) {
    foreach ($line in ($m.Groups[1].Value -split '\r?\n')) {
      $lm = [regex]::Match($line, '^\s*([\p{L}]+)\s*:\s*(.*?)\s*$')
      if (-not $lm.Success) { continue }
      $k = Norm $lm.Groups[1].Value
      $v = $lm.Groups[2].Value
      if (-not $v) { continue }
      switch ($k) {
        'galerie' { $gal.Add($v) }
        'atasament' { $p = $v -split '\s*\|\s*', 2; $att.Add(@{ href = $p[0].Trim(); name = $(if ($p.Count -gt 1) { $p[1].Trim() } else { '' }) }) }
        'video' { $vid.Add($v) }
        default { $meta[$k] = $v }
      }
    }
    $body = $t.Substring($m.Length)
  }
  if ($meta['ascuns'] -and (Norm $meta['ascuns']) -match '^(da|yes|true|1)$') { return $null }
  if ($f.Extension -ne '.html' -and $f.Extension -ne '.htm') { $body = Convert-Simple $body }
  $adresa = $meta['adresa']
  if (-not $adresa) { $adresa = '/' + (Slug $f.BaseName) }
  if (-not $adresa.StartsWith('/')) { $adresa = '/' + $adresa }
  $pcats = New-Object System.Collections.Generic.List[object]
  foreach ($key in 'categorii', 'etichete') {
    if (-not $meta[$key]) { continue }
    foreach ($n in ($meta[$key] -split '\s*[,;]\s*')) {
      if (-not $n) { continue }
      $c = $CATS[(Norm $n)]
      if ($c) { if (-not $pcats.Contains($c)) { $pcats.Add($c) } } else { Warn ('{0}: categoria „{1}” nu există în categorii.json' -f $f.Name, $n) }
    }
  }
  $isArticle = @($pcats | Where-Object { $_.tip -eq 'articole' }).Count -gt 0
  $date = Parse-Date $meta['data']
  if (-not $date -and $meta['data']) { Warn ('{0}: nu înțeleg data „{1}” (scrie-o ca 2026-12-04 10:30)' -f $f.Name, $meta['data']) }
  if (-not $date -and $isArticle) { $date = $f.LastWriteTime }
  $main = @($pcats | Where-Object { -not $_.eticheta }) + @($pcats | Where-Object { $_.eticheta }) | Select-Object -First 1
  $titlu = $meta['titlu']
  if (-not $titlu) { $titlu = $f.BaseName; Warn ("{0}: lipsește titlul" -f $f.Name) }
  return [pscustomobject]@{
    file = $f.Name; titlu = $titlu; adresa = $adresa.TrimEnd('/'); data = $date; cats = $pcats; main = $main; isArticle = $isArticle
    imagine = $meta['imagine']; galerie = $gal; atasamente = $att; video = $vid; sapou = $meta['sapou']; descriere = $meta['descriere']; corp = $body.Trim()
    supratitlu = $meta['supratitlu']; sus = ''; laterala = ''
    docs = $null; html = $null; text = ''
  }
}

$PAGES = New-Object System.Collections.Generic.List[object]
$BYPATH = @{}
foreach ($f in (Get-ChildItem (Join-Path $CDIR 'pagini') -File | Where-Object { $_.Extension -in '.html', '.htm', '.md', '.txt' })) {
  $p = Read-Page $f
  if (-not $p) { continue }
  if ($BYPATH.ContainsKey($p.adresa)) { Warn ("{0}: adresa {1} este folosită și de {2}" -f $p.file, $p.adresa, $BYPATH[$p.adresa].file); continue }
  $BYPATH[$p.adresa] = $p
  $PAGES.Add($p)
}
$ARTICLES = @($PAGES | Where-Object { $_.isArticle } | Sort-Object -Property @{ Expression = { $_.data }; Descending = $true }, @{ Expression = { $_.titlu } })
foreach ($a in $ARTICLES) {
  foreach ($c in $a.cats) { $c.items.Add($a) }
  $NOUTATI.items.Add($a)
}
foreach ($c in ($CATLIST | Where-Object { $_.tip -eq 'pagini' })) {
  foreach ($p in $PAGES) { if ($p.cats.Contains($c)) { $c.items.Add($p) } }
}
Say ("Pagini citite: {0} (din care articole: {1})" -f $PAGES.Count, $ARTICLES.Count)

# ---------------------------------------------------------------- meniul
$TRAIL = @{}
function Walk($items, $prefix) {
  foreach ($it in $items) {
    $tr = @($prefix) + @($it)
    if (-not $TRAIL.ContainsKey($it.link)) { $TRAIL[$it.link] = $tr }
    if ($it.copii) { Walk $it.copii $tr }
  }
}
Walk $NAV.meniu @()
$INFOPUB = @{}
foreach ($g in $NAV.informatiiPublice.grupuri) { foreach ($l in $g.linkuri) { $INFOPUB[$l.link] = $true } }
function TopFor([string]$path, $page) {
  if ($TRAIL.ContainsKey($path)) { return $TRAIL[$path][0].link }
  if ($page -and $page.main -and $TRAIL.ContainsKey($page.main.adresa)) { return $TRAIL[$page.main.adresa][0].link }
  return ''
}

# ---------------------------------------------------------------- antet și subsol
function Header-Html([string]$top) {
  $b = New-Object Text.StringBuilder
  $c = $SET.contact
  [void]$b.Append('<a class="skip" href="#continut">Sari la conținut</a>')
  [void]$b.Append('<div class="topbar"><div class="wrap topbar__in"><p class="topbar__addr">' + (Esc $c.adresa) + ' · Secretariat ' + (Esc $c.secretariat) + ' · ' + (Esc $c.email) + '</p><div class="topbar__links">')
  foreach ($l in $NAV.baraSus) { [void]$b.Append('<a href="' + (Esc $l.link) + '">' + (Esc $l.titlu) + '</a>') }
  [void]$b.Append('</div></div></div>')
  [void]$b.Append('<header class="header"><div class="wrap header__in"><a class="brand" href="/"><img src="/tema/img/logo.svg" alt="Sigla Colegiului Național „Vasile Alecsandri”" width="54" height="54"><span>' + $SET.numeAntet + '</span></a>')
  [void]$b.Append('<nav class="nav" id="meniu" aria-label="Navigare principală"><ul class="nav__list">')
  $i = 0
  $n = @($NAV.meniu).Count
  foreach ($it in $NAV.meniu) {
    $i++
    $cls = 'nav__item'
    if ($it.link -eq $top) { $cls += ' is-current' }
    if ($i -gt $n - 2) { $cls += ' nav__item--right' }
    [void]$b.Append('<li class="' + $cls + '"><a class="nav__link" href="' + (Esc $it.link) + '"' + $(if ($it.link -eq $top) { ' aria-current="true"' } else { '' }) + '>' + (Esc $it.titlu) + '</a>')
    if ($it.copii) {
      [void]$b.Append('<button class="nav__toggle" type="button" aria-expanded="false" aria-controls="sub-' + $i + '">' + (Icon 'jos' 16) + '<span class="sr-only">Submeniu ' + (Esc $it.titlu) + '</span></button><ul class="nav__sub" id="sub-' + $i + '">')
      foreach ($ch in $it.copii) {
        if ($ch.copii) {
          [void]$b.Append('<li class="nav__sub-group"><a href="' + (Esc $ch.link) + '">' + (Esc $ch.titlu) + '</a><ul>')
          foreach ($g in $ch.copii) { [void]$b.Append('<li><a href="' + (Esc $g.link) + '">' + (Esc $g.titlu) + '</a></li>') }
          [void]$b.Append('</ul></li>')
        } else { [void]$b.Append('<li><a href="' + (Esc $ch.link) + '">' + (Esc $ch.titlu) + '</a></li>') }
      }
      [void]$b.Append('</ul>')
    }
    [void]$b.Append('</li>')
  }
  [void]$b.Append('</ul></nav><div class="header__tools"><a class="search-btn" href="/cautare" aria-label="Caută în site">' + (Icon 'cauta' 18) + '</a><button class="menu-btn" type="button" aria-expanded="false" aria-controls="meniu">' + (Icon 'meniu' 20) + '<span>Meniu</span></button></div></div></header>')
  return $b.ToString()
}
function Footer-Html() {
  $c = $SET.contact
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<footer class="footer"><div class="footer__cols"><div class="footer__col footer__col--main"><p class="footer__name">' + $SET.numeAntet + '</p>')
  [void]$b.Append('<p>' + (Esc $c.adresaCompleta) + '<br>Secretariat: <a href="tel:+4' + ($c.secretariat -replace '\D', '') + '">' + (Esc $c.secretariat) + '</a><br>Director: <a href="tel:+4' + ($c.director -replace '\D', '') + '">' + (Esc $c.director) + '</a><br><a href="mailto:' + (Esc $c.email) + '">' + (Esc $c.email) + '</a></p>')
  [void]$b.Append('<p>Program cu părinții:<br>' + (($c.programParinti | ForEach-Object { Esc $_ }) -join '<br>') + '</p></div>')
  foreach ($col in $NAV.subsol) {
    [void]$b.Append('<div class="footer__col"><p class="footer__label">' + (Esc $col.titlu) + '</p>')
    foreach ($l in $col.linkuri) { [void]$b.Append('<a href="' + (Esc $l.link) + '">' + (Esc $l.titlu) + '</a>') }
    [void]$b.Append('</div>')
  }
  [void]$b.Append('</div><div class="footer__bottom"><p>© ' + (Get-Date).Year + ' ' + (Esc $SET.numeSite) + '</p><p><a href="/politica-de-confidentialitate">Politica de confidențialitate</a> · ' + (($NAV.social | ForEach-Object { '<a href="' + (Esc $_.link) + '">' + (Esc $_.titlu) + '</a>' }) -join ' · ') + '</p></div></footer>')
  return $b.ToString()
}

$CSSV = ''; $JSV = ''
function Page-Html([string]$title, [string]$desc, [string]$path, [string]$main, [string]$top, [string]$image, [string]$mainAttrs = '', [string]$type = 'website') {
  $full = $(if ($path -eq '/') { $SET.numeSite } else { $title + ' – ' + $SET.numeSite })
  if (-not $desc) { $desc = $SET.descriere }
  $desc = Short (PlainText $desc) 300
  if (-not $image) { $image = Img $SET.acasa.imagine 'card' }
  $abs = $(if ($image -match '^https?://') { $image } else { $SITEURL + $image })
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<!doctype html><html lang="ro"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
  [void]$b.Append('<title>' + (Esc $full) + '</title><meta name="description" content="' + (Esc $desc) + '"><link rel="canonical" href="' + (Esc ($SITEURL + $path)) + '">')
  [void]$b.Append('<meta property="og:type" content="' + $type + '"><meta property="og:title" content="' + (Esc $title) + '"><meta property="og:description" content="' + (Esc $desc) + '"><meta property="og:url" content="' + (Esc ($SITEURL + $path)) + '"><meta property="og:image" content="' + (Esc $abs) + '"><meta property="og:locale" content="ro_RO"><meta property="og:site_name" content="' + (Esc $SET.numeSite) + '">')
  if ($GitHub) { [void]$b.Append('<meta name="robots" content="noindex">') }
  [void]$b.Append('<meta name="theme-color" content="#872825"><link rel="icon" href="/tema/img/favicon.png" type="image/png"><link rel="apple-touch-icon" href="/tema/img/favicon.png">')
  [void]$b.Append('<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin><link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Barlow+Semi+Condensed:wght@500;600;700;800&amp;family=Barlow:ital,wght@0,400;0,500;0,600;1,400&amp;display=swap">')
  [void]$b.Append('<link rel="stylesheet" href="/tema/css/site.css?v=' + $CSSV + '"></head><body>')
  [void]$b.Append((Header-Html $top))
  [void]$b.Append('<main id="continut"' + $mainAttrs + '>' + $main + '</main>')
  [void]$b.Append($script:FOOTER)
  [void]$b.Append('<script src="/tema/js/site.js?v=' + $JSV + '" defer></script></body></html>')
  return $b.ToString()
}

# adresele pentru GitHub Pages: documentele vechi de la $FISDE, restul cu prefixul $BAZA
$FISDE = $(if ($FisiereDe) { $FisiereDe.TrimEnd('/') } else { $SITEURL + '/sites/default/files' })
$RX_ROOTURL = New-Object regex '(\s(?:href|src|value|action|data-list-base|data-index)=")/(?!/)'
$RX_OLDFILE = New-Object regex '(\s(?:href|src)=")/sites/default/files/([^"]*)'
# pe GitHub, fișierele vechi descărcate deja (pozele) se pun direct în site; restul se deschid din depozit
$GHLOCAL = @{}
function Fix-OldFile($mt) {
  $path = [Net.WebUtility]::HtmlDecode($mt.Groups[2].Value)
  $local = LocalFile ('/sites/default/files/' + $path)
  if ($local -and (LfsSize $local) -lt 0) { $GHLOCAL[$local] = $true; return $mt.Value }
  # GitHub trimite PDF-urile din depozit doar ca descărcare; pagina /document/ le afișează în browser
  $clean = [uri]::UnescapeDataString(($path -split '[?#]')[0])
  if ($mt.Groups[1].Value.TrimStart().StartsWith('href') -and $clean -match '\.pdf$') {
    return $mt.Groups[1].Value + '/document/?f=' + [uri]::EscapeDataString($clean).Replace('%2F', '/')
  }
  return $mt.Groups[1].Value + $FISDE + '/' + $mt.Groups[2].Value
}
# PDF-urile se deschid într-o fereastră nouă
$RX_PDFLINK = New-Object regex '<a\b[^>]*?\shref="[^"]+?\.pdf(?:[?#][^"]*)?"[^>]*>', 'IgnoreCase'
function Pdf-NewWindow([string]$html) {
  return Replace-Matches $html $RX_PDFLINK {
    param($mt)
    $tag = $mt.Value
    if ($tag -match '\starget=') { return $tag }
    $add = ' target="_blank"'
    if ($tag -notmatch '\srel=') { $add += ' rel="noopener"' }
    return $tag.Substring(0, $tag.Length - 1) + $add + '>'
  }
}
function Fix-Urls([string]$html) {
  $html = Pdf-NewWindow $html
  if ($GitHub) { $html = Replace-Matches $html $RX_OLDFILE { param($mt) Fix-OldFile $mt } }
  if ($BAZA) {
    $html = $RX_ROOTURL.Replace($html, '${1}' + $BAZA + '/')
    $html = $html.Replace('url=/', 'url=' + $BAZA + '/').Replace('location.replace("/', 'location.replace("' + $BAZA + '/')
  }
  return $html
}

$SITEMAP = New-Object System.Collections.Generic.List[object]
function Write-Page([string]$path, [string]$html, [bool]$inSitemap = $true, $lastmod = $null) {
  $html = Fix-Urls $html
  $rel = $path.Trim('/')
  $dir = $(if ($rel) { Join-Path $OUT ($rel.Replace('/', '\')) } else { $OUT })
  [void][IO.Directory]::CreateDirectory($dir)
  [IO.File]::WriteAllText((Join-Path $dir 'index.html'), $html, $utf8)
  if ($inSitemap) { $SITEMAP.Add(@{ path = $path; lastmod = $lastmod }) }
}

# ---------------------------------------------------------------- textul articolelor
$RX_EMPTY_P = New-Object regex '<p[^>]*>(?:\s|&nbsp;|&#160;|<br\s*/?>|</?(?:strong|em|b|i|u)>)*</p>', 'IgnoreCase'
$RX_FILE_P = New-Object regex '<p[^>]*>(?:\s|&nbsp;|<strong>|<em>|<b>|<u>)*<a\s[^>]*?href="([^"]+?\.(?:pdf|docx?|xlsx?|pptx?|odt|ods|odp|rar|zip|mp3|mp4|jpe?g|png))"[^>]*>(.*?)</a>(?:\s|&nbsp;|</strong>|</em>|</b>|</u>|<br\s*/?>)*</p>', 'IgnoreCase,Singleline'
$RX_CNVA = New-Object regex '(href|src)="(?:https?:)?//(?:www\.)?cnvais\.ro(/[^"]*)?"', 'IgnoreCase'
$RX_TABLETAG = New-Object regex '<(table|tbody|thead|tr|td|th|col|colgroup)\b([^>]*)>', 'IgnoreCase'
$RX_IMG = New-Object regex '<img\b[^>]*>', 'IgnoreCase'
$RX_FILEREF = New-Object regex '(?:href|src)="(/(?:sites/default/files|fisiere)/[^"#?]+)', 'IgnoreCase'
$MISSOLD = 0
# înlocuiește fiecare potrivire cu rezultatul funcției $fn (fără MatchEvaluator, care strică obiectele create în el)
function Replace-Matches([string]$text, [regex]$rx, [scriptblock]$fn) {
  $ms = $rx.Matches($text)
  if ($ms.Count -eq 0) { return $text }
  $sb = New-Object Text.StringBuilder
  $pos = 0
  foreach ($mt in $ms) {
    [void]$sb.Append($text, $pos, $mt.Index - $pos)
    [void]$sb.Append([string](& $fn $mt))
    $pos = $mt.Index + $mt.Length
  }
  [void]$sb.Append($text, $pos, $text.Length - $pos)
  return $sb.ToString()
}
function Process-Body($p) {
  $docs = New-Object System.Collections.Generic.List[object]
  $p.docs = $docs
  $b = $p.corp
  if (-not $b) { return '' }
  $b = Replace-Matches $b $RX_CNVA { param($m) $m.Groups[1].Value + '="' + $(if ($m.Groups[2].Value) { $m.Groups[2].Value } else { '/' }) + '"' }
  $b = [regex]::Replace($b, '(href|src)="(?!https?:|/|#|mailto:|tel:|data:|javascript:|ftp:)([^"]+)"', '$1="/$2"')
  foreach ($lm in $RX_FILEREF.Matches($b)) {
    $u = [Net.WebUtility]::HtmlDecode($lm.Groups[1].Value)
    if (LocalFile $u) { continue }
    if ($u.StartsWith('/fisiere/')) { Warn ('{0}: fișierul {1} nu există în folderul „fisiere”' -f $p.file, $u) } elseif (-not $GitHub) { $script:MISSOLD++ }
  }
  $b = [regex]::Replace($b, '\sstyle="[^"]*"', '')
  $b = Replace-Matches $b $RX_TABLETAG {
    param($m)
    $at = [regex]::Replace($m.Groups[2].Value, '\s(width|height|border|cellpadding|cellspacing|align|valign|bgcolor)="[^"]*"', '')
    '<' + $m.Groups[1].Value + $at + '>'
  }
  $b = $RX_EMPTY_P.Replace($b, '')
  $b = [regex]::Replace($b, '<table', '<div class="table-wrap"><table', 'IgnoreCase')
  $b = [regex]::Replace($b, '</table>', '</table></div>', 'IgnoreCase')
  $b = Replace-Matches $b $RX_IMG {
    param($m)
    $tag = $m.Value
    $sm = [regex]::Match($tag, '\ssrc="([^"]*)"')
    if ($sm.Success) { $tag = $tag.Replace($sm.Value, ' src="' + (Esc (Img ([Net.WebUtility]::HtmlDecode($sm.Groups[1].Value)) 'mare')) + '"') }
    if ($tag -notmatch '\salt=') { $tag = $tag -replace '^<img', '<img alt=""' }
    $tag -replace '^<img', '<img loading="lazy" decoding="async"'
  }
  $b = [regex]::Replace($b, '<iframe\b', '<iframe loading="lazy" title="Conținut încorporat"', 'IgnoreCase')
  # paragrafele care conțin doar un link spre un fișier devin „documente”
  $fileParas = $RX_FILE_P.Matches($b)
  $moveToSide = $p.isArticle -and $fileParas.Count -gt 0 -and $fileParas.Count -le 12
  $b = Replace-Matches $b $RX_FILE_P {
    param($m)
    $href = [Net.WebUtility]::HtmlDecode($m.Groups[1].Value)
    $name = PlainText $m.Groups[2].Value
    if ($moveToSide) { $docs.Add(@{ href = $href; name = $name }); return '' }
    return (DocLink $href $name 'doc doc--inline')
  }
  return $b.Trim()
}
# blocurile marcate în conținut: <!-- sus --> … <!-- /sus --> ajunge pe toată lățimea, sub antet,
# iar <!-- laterala --> … <!-- /laterala --> ajunge sus în coloana din dreapta
$RX_BLOC = New-Object regex '<!--\s*(sus|laterala)\s*-->(.*?)<!--\s*/\s*\1\s*-->', 'Singleline, IgnoreCase'
function Split-Blocks($p) {
  if (-not $p.html) { return }
  $bl = @{ sus = ''; laterala = '' }
  $p.html = (Replace-Matches $p.html $RX_BLOC { param($mt) $bl[$mt.Groups[1].Value.ToLowerInvariant()] += $mt.Groups[2].Value.Trim(); '' }).Trim()
  $p.sus = $bl['sus']
  $p.laterala = $bl['laterala']
}

function YouTubeId([string]$u) {
  $m = [regex]::Match($u, '(?:youtu\.be/|[?&]v=|/embed/|/shorts/|/live/)([A-Za-z0-9_-]{11})')
  if ($m.Success) { return $m.Groups[1].Value }
  return $null
}

# ---------------------------------------------------------------- bucăți de pagină
function Crumbs($items) {
  # items: listă de @(titlu, link); ultimul este pagina curentă
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<nav class="wrap crumbs" aria-label="Cale de navigare"><a href="/">Acasă</a>')
  $n = @($items).Count
  for ($i = 0; $i -lt $n; $i++) {
    $it = $items[$i]
    [void]$b.Append('<span aria-hidden="true">/</span>')
    if ($i -eq $n - 1) { [void]$b.Append('<span aria-current="page">' + (Esc (Short $it[0] 60)) + '</span>') }
    else { [void]$b.Append('<a href="' + (Esc $it[1]) + '">' + (Esc $it[0]) + '</a>') }
  }
  [void]$b.Append('</nav>')
  return $b.ToString()
}
function DateBlock($d, [string]$cls = 'date-block') {
  if (-not $d) { return '<span class="' + $cls + '"><b>–</b></span>' }
  return '<span class="' + $cls + '"><b>' + $d.Day.ToString('00') + '</b><span>' + $LUNI_SCURT[$d.Month] + ' ' + $d.Year + '</span></span>'
}
function CoverOf($p) {
  if ($p.imagine) { return $p.imagine }
  if ($p.galerie.Count) { return $p.galerie[0] }
  return ''
}
function RowCard($a, [bool]$showCat = $false) {
  $cat = $(if ($showCat -and $a.main) { '<span class="row-card__cat">' + (Esc $a.main.nume) + '</span>' } else { '' })
  return '<a class="row-card" href="' + (Esc $a.adresa) + '">' + (DateBlock $a.data) + '<span class="row-card__text">' + $cat + '<span class="row-card__title">' + (Esc $a.titlu) + '</span></span></a>'
}
function Card($a) {
  $cover = CoverOf $a
  if ($cover -and -not (IsGeneric $cover)) { $media = '<img class="card__img" src="' + (Esc (Img $cover 'card')) + '" alt="" loading="lazy">' }
  elseif ($a.data) { $media = '<span class="card__ph"><b>' + $a.data.Day.ToString('00') + '</b><span>' + $LUNI[$a.data.Month] + '<br>' + $a.data.Year + '</span></span>' }
  else { $media = '<span class="card__ph"></span>' }
  return '<a class="card" href="' + (Esc $a.adresa) + '">' + $media + '<span class="card__body"><span class="card__date">' + (Esc (DataLunga $a.data)) + '</span><span class="card__title">' + (Esc $a.titlu) + '</span></span></a>'
}
function TitleClass([string]$t, [string]$base) {
  if ($t.Length -gt 120) { return $base + ' ' + $base + '--xlong' }
  if ($t.Length -gt 64) { return $base + ' ' + $base + '--long' }
  return $base
}
function SideNav($p) {
  $tr = $TRAIL[$p.adresa]
  if ($tr) {
    $top = $tr[0]
    if (-not $top.copii) { return '' }
    $b = New-Object Text.StringBuilder
    [void]$b.Append('<nav class="side-nav" aria-label="' + (Esc $top.titlu) + '"><p class="eyebrow eyebrow--sm">' + (Esc $(if ($top.titluComplet) { $top.titluComplet } else { $top.titlu })) + '</p><ul>')
    foreach ($ch in $top.copii) {
      [void]$b.Append('<li><a href="' + (Esc $ch.link) + '"' + $(if ($ch.link -eq $p.adresa) { ' aria-current="page"' } else { '' }) + '>' + (Esc $ch.titlu) + '</a>')
      if ($ch.copii) {
        [void]$b.Append('<ul>')
        foreach ($g in $ch.copii) { [void]$b.Append('<li><a href="' + (Esc $g.link) + '"' + $(if ($g.link -eq $p.adresa) { ' aria-current="page"' } else { '' }) + '>' + (Esc $g.titlu) + '</a></li>') }
        [void]$b.Append('</ul>')
      }
      [void]$b.Append('</li>')
    }
    [void]$b.Append('</ul></nav>')
    return $b.ToString()
  }
  if ($INFOPUB.ContainsKey($p.adresa)) {
    $b = New-Object Text.StringBuilder
    [void]$b.Append('<nav class="side-nav" aria-label="Informații publice"><p class="eyebrow eyebrow--sm">Informații publice</p><ul>')
    foreach ($g in $NAV.informatiiPublice.grupuri) { foreach ($l in $g.linkuri) { [void]$b.Append('<li><a href="' + (Esc $l.link) + '"' + $(if ($l.link -eq $p.adresa) { ' aria-current="page"' } else { '' }) + '>' + (Esc $l.titlu) + '</a></li>') } }
    [void]$b.Append('</ul></nav>')
    return $b.ToString()
  }
  return ''
}
function DocsCard($list) {
  if ($null -eq $list -or $list.Count -eq 0) { return '' }
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<div class="side-card"><p class="eyebrow eyebrow--sm">Documente atașate</p>')
  foreach ($d in $list) { [void]$b.Append((DocLink $d.href $d.name)) }
  [void]$b.Append('</div>')
  return $b.ToString()
}
function LinksCard() {
  $l = $SET.linkuriArticol
  if (-not $l) { return '' }
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<div class="side-dark"><p class="eyebrow eyebrow--gold eyebrow--sm">' + (Esc $l.titlu) + '</p>')
  foreach ($x in $l.linkuri) { [void]$b.Append('<a href="' + (Esc $x.link) + '">' + (Esc $x.titlu) + ' <span aria-hidden="true">→</span></a>') }
  [void]$b.Append('</div>')
  return $b.ToString()
}
function GalleryHtml($p, [string]$headerImg) {
  $imgs = @($p.galerie | Where-Object { $_ -and -not (IsGeneric $_) } | Select-Object -Unique)
  if ($imgs.Count -eq 0) { return '' }
  if ($imgs.Count -eq 1 -and $headerImg -and (UrlPath $imgs[0]) -eq (UrlPath $headerImg)) { return '' }
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<section aria-label="Galerie foto"><h2 class="block-title">Galerie foto</h2><div class="gallery">')
  $i = 0
  foreach ($g in $imgs) {
    $i++
    [void]$b.Append('<a href="' + (Esc (Img $g 'mare')) + '"><img src="' + (Esc (Img $g 'card')) + '" alt="' + (Esc ('Fotografia ' + $i + ' din ' + $imgs.Count)) + '" loading="lazy" decoding="async"></a>')
  }
  [void]$b.Append('</div></section>')
  return $b.ToString()
}
function VideosHtml($p) {
  if ($p.video.Count -eq 0) { return '' }
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<section aria-label="Video"><h2 class="block-title">Video</h2><div class="videos">')
  foreach ($v in $p.video) {
    $id = YouTubeId $v
    if ($id) { [void]$b.Append('<div class="video"><iframe src="https://www.youtube-nocookie.com/embed/' + $id + '" title="Video YouTube" loading="lazy" allow="accelerometer; encrypted-media; gyroscope; picture-in-picture" allowfullscreen></iframe></div>') }
    else { [void]$b.Append('<p><a class="link-arrow" href="' + (Esc $v) + '">Vezi înregistrarea video ' + (Icon 'sageata' 16) + '</a></p>') }
  }
  [void]$b.Append('</div></section>')
  return $b.ToString()
}
function ShareRow([string]$path) {
  $u = [uri]::EscapeDataString($SITEURL + $path)
  return '<div class="share"><span>Distribuie</span><a href="https://www.facebook.com/sharer/sharer.php?u=' + $u + '" target="_blank" rel="noopener">Facebook</a><button type="button" data-copy-link>Copiază linkul</button><button type="button" data-print>Tipărește</button></div>'
}
function PillLinks($links) {
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<div class="split__body">')
  foreach ($l in $links) { [void]$b.Append('<a class="pill-link" href="' + (Esc $l.link) + '">' + (Esc $l.titlu) + ' <span aria-hidden="true">→</span></a>') }
  [void]$b.Append('</div>')
  return $b.ToString()
}

# ---------------------------------------------------------------- pregătirea folderului „site”
[void][IO.Directory]::CreateDirectory($OUT)
foreach ($item in (Get-ChildItem $OUT -Force)) {
  if ($item.PSIsContainer -and $item.Name -in 'img', 'sites', 'fisiere') { continue }
  try { Remove-Item $item.FullName -Recurse -Force -ErrorAction Stop }
  catch { Warn ('Nu am putut șterge ' + $item.Name + ' (e deschis în alt program?). Va fi suprascris.') }
}
[void][IO.Directory]::CreateDirectory((Join-Path $OUT 'tema'))
Copy-Item (Join-Path $TEMA '*') (Join-Path $OUT 'tema') -Recurse -Force
function ShortHash([string]$file) { return (Get-FileHash $file -Algorithm MD5).Hash.Substring(0, 8).ToLowerInvariant() }
$CSSV = ShortHash (Join-Path $TEMA 'css\site.css')
$JSV = ShortHash (Join-Path $TEMA 'js\site.js')
$FOOTER = Footer-Html
Say 'Folderul site a fost pregătit'

# ---------------------------------------------------------------- articole și pagini
$INDEX = New-Object System.Collections.Generic.List[object]
foreach ($p in $PAGES) { $p.html = Process-Body $p; Split-Blocks $p; $p.text = PlainText (([string]$p.sapou) + ' ' + $p.html) }

foreach ($p in $PAGES) {
  if ($p.adresa -eq '/contact' -or $p.adresa -eq '') { continue }
  $top = TopFor $p.adresa $p
  $cover = CoverOf $p
  $headerImg = $(if ($cover -and -not (IsGeneric $cover)) { $cover } else { '' })
  $m = New-Object Text.StringBuilder

  # cale de navigare
  $ctrail = @()
  if ($TRAIL.ContainsKey($p.adresa)) { foreach ($t in $TRAIL[$p.adresa]) { if ($t.link -ne $p.adresa) { $ctrail += , @($t.titlu, $t.link) } } }
  elseif ($p.main) {
    if ($p.main.eticheta -and $p.main.parinte) { $par = $CATS[(Norm $p.main.parinte)]; if ($par) { $ctrail += , @($par.nume, $par.adresa) } }
    $ctrail += , @($p.main.nume, $p.main.adresa)
  }
  elseif ($INFOPUB.ContainsKey($p.adresa)) { $ctrail += , @('Informații publice', '/informatii-publice') }
  $ctrail += , @($p.titlu, $p.adresa)
  [void]$m.Append((Crumbs $ctrail))

  # antetul articolului
  [void]$m.Append('<section class="wrap art-head' + $(if ($headerImg) { '' } else { ' art-head--plain' }) + '"><div class="art-head__text">')
  if ($p.isArticle) {
    [void]$m.Append('<div class="art-head__meta">')
    foreach ($c in $p.cats) { [void]$m.Append('<a class="tag' + $(if ($c -ne $p.main) { ' tag--soft' } else { '' }) + '" href="' + (Esc $c.adresa) + '">' + (Esc $c.nume) + '</a>') }
    if ($p.data) { [void]$m.Append('<time class="meta-date" datetime="' + $p.data.ToString('yyyy-MM-ddTHH:mm') + '">' + (DataLunga $p.data) + '</time>') }
    [void]$m.Append('</div>')
  }
  if ($p.supratitlu) { [void]$m.Append('<p class="eyebrow">' + (Esc $p.supratitlu) + '</p>') }
  [void]$m.Append('<h1 class="' + (TitleClass $p.titlu 'art-head__title') + '">' + (Esc $p.titlu) + '</h1>')
  if ($p.sapou) { [void]$m.Append('<div class="art-head__lead">' + $(if ($p.sapou.TrimStart().StartsWith('<')) { $p.sapou } else { '<p>' + (Esc $p.sapou) + '</p>' }) + '</div>') }
  [void]$m.Append('</div>')
  if ($headerImg) { [void]$m.Append('<div class="art-head__media"><img src="' + (Esc (Img $headerImg 'mare')) + '" alt="" fetchpriority="high"></div>') }
  [void]$m.Append('</section>')
  if ($p.sus) { [void]$m.Append('<div class="wrap page-top">' + $p.sus + '</div>') }

  # conținut + coloana laterală
  $docs = New-Object System.Collections.Generic.List[object]
  foreach ($d in $p.atasamente) { $docs.Add($d) }
  foreach ($d in $p.docs) { $docs.Add($d) }
  $landing = (-not $p.html) -and $TRAIL.ContainsKey($p.adresa) -and $TRAIL[$p.adresa][-1].copii
  $side = New-Object Text.StringBuilder
  if ($p.laterala) { [void]$side.Append($p.laterala) }
  if ($p.isArticle) {
    [void]$side.Append((DocsCard $docs))
    [void]$side.Append((LinksCard))
  } else {
    if (-not $landing) { [void]$side.Append((SideNav $p)) }
    [void]$side.Append((DocsCard $docs))
  }
  $sideHtml = $side.ToString()
  [void]$m.Append('<div class="wrap layout' + $(if ($sideHtml) { '' } else { ' layout--narrow' }) + '"><div class="layout__main"' + $(if ($landing) { ' style="max-width:none"' } else { '' }) + '>')
  if ($p.html) { [void]$m.Append('<div class="prose">' + $p.html + '</div>') }
  elseif ($landing) { [void]$m.Append((PillLinks $TRAIL[$p.adresa][-1].copii)) }
  [void]$m.Append((GalleryHtml $p $headerImg))
  [void]$m.Append((VideosHtml $p))
  if ($p.isArticle) { [void]$m.Append((ShareRow $p.adresa)) }
  [void]$m.Append('</div>')
  if ($sideHtml) { [void]$m.Append('<aside class="layout__side">' + $sideHtml + '</aside>') }
  [void]$m.Append('</div>')

  # mai multe din aceeași categorie
  if ($p.isArticle -and $p.main) {
    $more = @($p.main.items | Where-Object { $_ -ne $p } | Select-Object -First 3)
    if ($more.Count) {
      [void]$m.Append('<section class="more"><div class="more__in"><div class="section-head" style="margin-bottom:0"><h2 class="h-section">Mai multe din ' + (Esc $p.main.nume) + '</h2><a class="link-arrow" href="' + (Esc $p.main.adresa) + '">Toate articolele ' + (Icon 'sageata' 16) + '</a></div><div class="cards">')
      foreach ($a in $more) { [void]$m.Append((Card $a)) }
      [void]$m.Append('</div></div></section>')
    }
  }

  $desc = $(if ($p.descriere) { $p.descriere } else { Short $p.text 280 })
  $og = $(if ($headerImg) { Img $headerImg 'card' } else { '' })
  Write-Page $p.adresa (Page-Html $p.titlu $desc $p.adresa $m.ToString() $top $og '' $(if ($p.isArticle) { 'article' } else { 'website' })) $true $p.data
  $INDEX.Add([ordered]@{ t = $p.titlu; u = $p.adresa; d = $(if ($p.data -and $p.isArticle) { $p.data.ToString('yyyy-MM-dd') } else { '' }); dd = $(if ($p.data -and $p.isArticle) { DataLunga $p.data } else { '' }); c = @($p.cats | ForEach-Object { $_.nume }); x = (Short $p.text 600) })
}
Say ("Articole și pagini scrise: {0}" -f $PAGES.Count)

# ---------------------------------------------------------------- pagini de categorie
function CatChips($cat) {
  $active = $cat
  if ($cat.eticheta -and $cat.parinte) { $active = $CATS[(Norm $cat.parinte)] }
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<nav class="chips" aria-label="Categorii"><a class="chip' + $(if ($active -eq $NOUTATI) { ' is-active' } else { '' }) + '" href="/noutati">Toate</a>')
  foreach ($c in $MAINCATS) { [void]$b.Append('<a class="chip' + $(if ($c -eq $active) { ' is-active' } else { '' }) + '" href="' + (Esc $c.adresa) + '">' + (Esc $c.nume) + '</a>') }
  [void]$b.Append('</nav>')
  return $b.ToString()
}
function SubChips($cat) {
  $parent = $(if ($cat.eticheta) { $CATS[(Norm $cat.parinte)] } else { $cat })
  if (-not $parent) { return '' }
  $subs = @($CATLIST | Where-Object { $_.eticheta -and $_.parinte -and (Norm $_.parinte) -eq (Norm $parent.nume) -and $_.items.Count -gt 0 })
  if ($subs.Count -eq 0) { return '' }
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<nav class="chips" aria-label="Subcategorii" style="padding-top:16px"><a class="chip' + $(if ($cat -eq $parent) { ' is-active' } else { '' }) + '" href="' + (Esc $parent.adresa) + '">Toate din ' + (Esc $parent.nume) + '</a>')
  foreach ($s in $subs) { [void]$b.Append('<a class="chip' + $(if ($s -eq $cat) { ' is-active' } else { '' }) + '" href="' + (Esc $s.adresa) + '">' + (Esc $s.nume) + '</a>') }
  [void]$b.Append('</nav>')
  return $b.ToString()
}
function YearsOf($cat) {
  $g = @{}
  foreach ($a in $cat.items) { if ($a.data) { $y = AnScolar $a.data; $g[$y] = 1 + [int]$g[$y] } }
  return @($g.GetEnumerator() | Sort-Object Name -Descending)
}
function CatHead($cat, [string]$eyebrow, [string]$title) {
  $long = $(if ($title.Length -gt 16) { ' cat-head__title--long' } else { '' })
  $b = '<section class="wrap cat-head"><div class="cat-head__text"><p class="eyebrow">' + (Esc $eyebrow) + '</p><h1 class="cat-head__title' + $long + '">' + (Esc $title) + '</h1>'
  if ($cat.descriere) { $b += '<p class="cat-head__lead">' + (Esc $cat.descriere) + '</p>' }
  $b += '</div><form class="search-pill" role="search" action="/cautare" method="get">' + (Icon 'cauta' 18) + '<input type="search" name="q" placeholder="Caută în ' + (Esc $cat.nume) + '" aria-label="Caută în ' + (Esc $cat.nume) + '">'
  if ($cat -ne $NOUTATI) { $b += '<input type="hidden" name="cat" value="' + (Esc $cat.nume) + '">' }
  $b += '<button type="submit">Caută</button></form></section>'
  return $b
}
function Filters($cat, $years, [string]$currentYear) {
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<div class="wrap"><div class="filters">' + (CatChips $cat))
  if ($years.Count -gt 1) {
    [void]$b.Append('<label class="select-pill"><span class="sr-only">Alege anul școlar</span><select data-go><option value="' + (Esc $cat.adresa) + '">An școlar: toți</option>')
    foreach ($y in $years) { [void]$b.Append('<option value="' + (Esc ($cat.adresa + '/arhiva/' + $y.Name + '/')) + '"' + $(if ($y.Name -eq $currentYear) { ' selected' } else { '' }) + '>' + (AnScolarText $y.Name) + '</option>') }
    [void]$b.Append('</select>' + (Icon 'jos' 14) + '</label>')
  }
  [void]$b.Append('</div>' + (SubChips $cat) + '</div>')
  return $b.ToString()
}
function ArchiveBand($cat, $years, [string]$currentYear) {
  if ($years.Count -lt 2) { return '' }
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<section class="archive"><div class="archive__in"><div class="archive__head"><div><p class="eyebrow eyebrow--gold eyebrow--sm">Arhivă</p><h2 class="h-section">' + (Esc $cat.nume) + ' pe ani școlari</h2></div><p>Toate cele ' + (Articole $cat.items.Count) + ', grupate pe ani școlari.</p></div><div class="years">')
  foreach ($y in $years) { [void]$b.Append('<a class="year" href="' + (Esc ($cat.adresa + '/arhiva/' + $y.Name + '/')) + '"' + $(if ($y.Name -eq $currentYear) { ' aria-current="page"' } else { '' }) + '><b>' + (AnScolarText $y.Name) + '</b><span>' + (Articole $y.Value) + '</span></a>') }
  [void]$b.Append('</div></div></section>')
  return $b.ToString()
}
function Pager([string]$base, [int]$page, [int]$npages) {
  if ($npages -le 1) { return '<div class="pager" style="padding-top:24px"></div>' }
  $url = { param($n) if ($n -le 1) { $base } else { $base.TrimEnd('/') + '/pagina/' + $n + '/' } }
  $b = New-Object Text.StringBuilder
  [void]$b.Append('<nav class="wrap pager" aria-label="Paginare">')
  if ($page -gt 1) { [void]$b.Append('<a class="pager__step" href="' + (& $url ($page - 1)) + '">← Anterioare</a>') } else { [void]$b.Append('<span class="pager__step is-disabled">← Anterioare</span>') }
  $shown = New-Object System.Collections.Generic.SortedSet[int]
  foreach ($n in 1, 2, ($page - 1), $page, ($page + 1), ($npages - 1), $npages) { if ($n -ge 1 -and $n -le $npages) { [void]$shown.Add($n) } }
  $prev = 0
  foreach ($n in $shown) {
    if ($n - $prev -gt 1) { [void]$b.Append('<span class="pager__gap" aria-hidden="true">…</span>') }
    [void]$b.Append('<a href="' + (& $url $n) + '"' + $(if ($n -eq $page) { ' aria-current="page"' } else { '' }) + '>' + $n + '</a>')
    $prev = $n
  }
  if ($page -lt $npages) { [void]$b.Append('<a class="pager__step" href="' + (& $url ($page + 1)) + '">Următoare →</a>') } else { [void]$b.Append('<span class="pager__step is-disabled">Următoare →</span>') }
  [void]$b.Append('</nav>')
  return $b.ToString()
}
function Featured($a) {
  $cover = CoverOf $a
  $media = $(if ($cover) { '<span class="featured__media"><img src="' + (Esc (Img $cover 'mare')) + '" alt=""></span>' } else { '' })
  $lead = $(if ($a.sapou) { PlainText $a.sapou } else { Short $a.text 220 })
  $tcls = $(if ($a.titlu.Length -gt 90) { 'featured__title" style="font-size:30px' } else { 'featured__title' })
  return '<div class="wrap"><a class="featured" href="' + (Esc $a.adresa) + '">' + $media + '<span class="featured__text"><span class="featured__label">Cel mai recent · ' + (Esc (DataLunga $a.data)) + '</span><span class="' + $tcls + '">' + (Esc $a.titlu) + '</span>' + $(if ($lead) { '<span class="featured__lead">' + (Esc $lead) + '</span>' } else { '' }) + '<span class="btn btn--primary">Citește articolul ' + (Icon 'sageata' 16) + '</span></span></a></div>'
}

$catCount = 0
foreach ($cat in @($NOUTATI) + @($CATLIST | Where-Object { $_.tip -eq 'articole' })) {
  $items = $cat.items.ToArray()
  $years = YearsOf $cat
  $npages = [Math]::Max(1, [int][Math]::Ceiling($items.Count / $PERPAGE))
  $top = TopFor $cat.adresa $null
  if ($cat -eq $NOUTATI) { $top = '' }
  $ctrail = @()
  if ($cat.eticheta -and $cat.parinte) { $par = $CATS[(Norm $cat.parinte)]; if ($par) { $ctrail += , @($par.nume, $par.adresa) } }
  $eyebrow = $(if ($cat.eticheta -and $cat.parinte) { $cat.parinte } else { 'Noutăți' }) + ' · ' + (Articole $items.Count)
  $base = $cat.adresa + '/'
  for ($pg = 1; $pg -le $npages; $pg++) {
    $slice = @($items | Select-Object -Skip (($pg - 1) * $PERPAGE) -First $PERPAGE)
    $m = New-Object Text.StringBuilder
    [void]$m.Append((Crumbs ($ctrail + , @($cat.nume, $cat.adresa))))
    [void]$m.Append((CatHead $cat $eyebrow $cat.nume))
    [void]$m.Append((Filters $cat $years ''))
    if ($slice.Count -eq 0) { [void]$m.Append('<p class="wrap empty">Nu există încă articole în această categorie.</p>') }
    else {
      $rest = $slice
      if ($pg -eq 1) { [void]$m.Append((Featured $slice[0])); $rest = @($slice | Select-Object -Skip 1) }
      [void]$m.Append('<div class="wrap"><div class="list-grid">')
      foreach ($a in $rest) { [void]$m.Append((RowCard $a ($cat -eq $NOUTATI))) }
      [void]$m.Append('</div></div>')
      [void]$m.Append((Pager $base $pg $npages))
    }
    [void]$m.Append((ArchiveBand $cat $years ''))
    $path = $(if ($pg -eq 1) { $cat.adresa } else { $cat.adresa + '/pagina/' + $pg })
    $title = $(if ($pg -eq 1) { $cat.nume } else { $cat.nume + ' – pagina ' + $pg })
    $attrs = $(if ($pg -eq 1 -and $npages -gt 1) { ' data-list-base="' + (Esc $base) + '" data-list-pages="' + $npages + '"' } else { '' })
    Write-Page $path (Page-Html $title $cat.descriere $path $m.ToString() $top '' $attrs) ($pg -eq 1)
    $catCount++
  }
  foreach ($y in $years) {
    $yi = @($items | Where-Object { $_.data -and (AnScolar $_.data) -eq $y.Name })
    $m = New-Object Text.StringBuilder
    [void]$m.Append((Crumbs ($ctrail + , @($cat.nume, $cat.adresa) + , @(('Anul școlar ' + (AnScolarText $y.Name)), ''))))
    [void]$m.Append((CatHead $cat ('Arhivă · anul școlar ' + (AnScolarText $y.Name) + ' · ' + (Articole $yi.Count)) $cat.nume))
    [void]$m.Append((Filters $cat $years $y.Name))
    [void]$m.Append('<div class="wrap"><div class="list-grid">')
    foreach ($a in $yi) { [void]$m.Append((RowCard $a ($cat -eq $NOUTATI))) }
    [void]$m.Append('</div></div><div class="pager" style="padding-top:24px;padding-bottom:72px"></div>')
    [void]$m.Append((ArchiveBand $cat $years $y.Name))
    $path = $cat.adresa + '/arhiva/' + $y.Name
    Write-Page $path (Page-Html ($cat.nume + ' – anul școlar ' + (AnScolarText $y.Name)) $cat.descriere $path $m.ToString() $top '') $false
    $catCount++
  }
}
# categorii de pagini (catedre, reviste)
foreach ($cat in @($CATLIST | Where-Object { $_.tip -eq 'pagini' })) {
  $items = $cat.items.ToArray()
  $tr = $TRAIL[$cat.adresa]
  if ($tr -and $tr[-1].copii) {
    $order = @($tr[-1].copii | ForEach-Object { $_.link })
    $items = @($items | Sort-Object { $i = [array]::IndexOf($order, $_.adresa); if ($i -lt 0) { 999 } else { $i } }, titlu)
  } else { $items = @($items | Sort-Object titlu) }
  $m = New-Object Text.StringBuilder
  [void]$m.Append((Crumbs @(, @($cat.nume, $cat.adresa))))
  [void]$m.Append('<section class="wrap cat-head"><div class="cat-head__text"><p class="eyebrow">' + (Esc $(if ($cat.nume -eq 'Catedre') { 'Profesorii noștri' } else { $SET.numeSite })) + '</p><h1 class="cat-head__title">' + (Esc $cat.nume) + '</h1>' + $(if ($cat.descriere) { '<p class="cat-head__lead">' + (Esc $cat.descriere) + '</p>' } else { '' }) + '</div></section>')
  $allImg = $items.Count -gt 0 -and @($items | Where-Object { $c = CoverOf $_; -not $c -or (IsGeneric $c) }).Count -eq 0
  [void]$m.Append('<div class="wrap"><div class="tiles-grid">')
  foreach ($p in $items) {
    if ($allImg) { [void]$m.Append('<a class="page-card" href="' + (Esc $p.adresa) + '"><img src="' + (Esc (Img (CoverOf $p) 'card')) + '" alt="" loading="lazy"><span class="page-card__body">' + (Esc $p.titlu) + ' <span aria-hidden="true">→</span></span></a>') }
    else { [void]$m.Append('<a class="pill-link" href="' + (Esc $p.adresa) + '">' + (Esc $p.titlu) + ' <span aria-hidden="true">→</span></a>') }
  }
  [void]$m.Append('</div></div>')
  Write-Page $cat.adresa (Page-Html $cat.nume $cat.descriere $cat.adresa $m.ToString() (TopFor $cat.adresa $null) '') $true
  $catCount++
}
Say ("Pagini de categorie scrise: {0}" -f $catCount)

# ---------------------------------------------------------------- prima pagină
$ACASA = $SET.acasa
$m = New-Object Text.StringBuilder
$notice = $(if ($ACASA.anunt -and $BYPATH.ContainsKey($ACASA.anunt)) { $BYPATH[$ACASA.anunt] } else { $ARTICLES | Select-Object -First 1 })
[void]$m.Append('<section class="wrap hero"><div class="hero__text"><p class="eyebrow">' + (Esc $ACASA.eticheta) + '</p><h1 class="hero__title">' + (Esc $ACASA.titlu) + '</h1><p class="hero__lead">' + (Esc $ACASA.text) + '</p><div class="hero__actions">')
$bi = 0
foreach ($bt in $ACASA.butoane) { [void]$m.Append('<a class="btn ' + $(if ($bi -eq 0) { 'btn--primary' } else { 'btn--outline' }) + '" href="' + (Esc $bt.link) + '">' + (Esc $bt.titlu) + '</a>'); $bi++ }
[void]$m.Append('</div></div><div class="hero__media"><img src="' + (Esc (Img $ACASA.imagine 'mare')) + '" alt="' + (Esc $ACASA.imagineDescriere) + '" fetchpriority="high">')
if ($notice) { [void]$m.Append('<a class="hero__notice" href="' + (Esc $notice.adresa) + '"><span class="tag">Anunț</span><span>' + (Esc $notice.titlu) + '</span></a>') }
[void]$m.Append('</div></section>')
[void]$m.Append('<nav class="wrap tiles" aria-label="Acces rapid">')
foreach ($t in $ACASA.scurtaturi) { [void]$m.Append('<a class="tile" href="' + (Esc $t.link) + '">' + (Icon $t.icon 32) + '<span>' + (Esc $t.titlu) + '</span></a>') }
[void]$m.Append('</nav>')
# noutăți
$latest = @($ARTICLES | Select-Object -First 5)
$feat = $latest | Where-Object { $c = CoverOf $_; $c -and -not (IsGeneric $c) } | Select-Object -First 1
if (-not $feat) { $feat = $latest[0] }
[void]$m.Append('<section class="wrap section" aria-labelledby="noutati"><div class="section-head"><h2 class="h-section" id="noutati">Noutăți</h2><nav class="chips" aria-label="Categorii de noutăți"><a class="chip is-active" href="/noutati">Toate</a>')
foreach ($n in $ACASA.categoriiNoutati) { $c = $CATS[(Norm $n)]; if ($c) { [void]$m.Append('<a class="chip" href="' + (Esc $c.adresa) + '">' + (Esc $c.nume) + '</a>') } }
[void]$m.Append('</nav></div><div class="news">')
if ($feat) {
  $fc = CoverOf $feat
  [void]$m.Append('<article class="news__main"><a class="news__img" href="' + (Esc $feat.adresa) + '" tabindex="-1" aria-hidden="true"><img src="' + (Esc (Img $fc 'mare')) + '" alt="" loading="lazy"></a><p class="news__label">' + (Esc $(if ($feat.main) { $feat.main.nume + ' · ' } else { '' })) + (Esc (DataLunga $feat.data)) + '</p><h3 class="news__title"><a href="' + (Esc $feat.adresa) + '">' + (Esc $feat.titlu) + '</a></h3></article>')
}
[void]$m.Append('<div class="news__list">')
foreach ($a in ($latest | Where-Object { $_ -ne $feat } | Select-Object -First 4)) {
  $c = CoverOf $a
  $thumb = $(if ($c -and -not (IsGeneric $c)) { '<img src="' + (Esc (Img $c 'card')) + '" alt="" loading="lazy">' } else { DateBlock $a.data 'date-block date-block--sm' })
  [void]$m.Append('<a class="news-row" href="' + (Esc $a.adresa) + '">' + $thumb + '<span class="news-row__text"><span class="news-row__date">' + (Esc (DataLunga $a.data)) + '</span><span class="news-row__title">' + (Esc $a.titlu) + '</span></span></a>')
}
[void]$m.Append('<a class="link-arrow" href="/noutati">Toate noutățile ' + (Icon 'sageata' 16) + '</a></div></div></section>')
# valori
$VAL = $ACASA.valori
[void]$m.Append('<section class="dark"><div class="dark__in"><div class="dark__head"><h2 class="h-section">' + (Esc $VAL.titlu) + '</h2><a class="btn btn--gold" href="' + (Esc $VAL.buton.link) + '">' + (Esc $VAL.buton.titlu) + '</a></div><div class="pillars">')
foreach ($col in $VAL.coloane) { [void]$m.Append('<div class="pillar"><h3>' + (Esc $col.titlu) + '</h3><p>' + (Esc $col.text) + '</p></div>') }
[void]$m.Append('</div></div></section>')
# catedre
$catTop = @($NAV.meniu | Where-Object { $_.link -eq '/catedre' }) | Select-Object -First 1
if ($catTop) {
  [void]$m.Append('<section class="wrap section split"><div class="split__intro"><p class="eyebrow eyebrow--sm">' + (Esc $ACASA.catedre.eticheta) + '</p><h2 class="h-section">' + (Esc $ACASA.catedre.titlu) + '</h2><p>' + (Esc $ACASA.catedre.text) + '</p></div>' + (PillLinks $catTop.copii) + '</section>')
}
# școală europeană
$EUR = $ACASA.europa
[void]$m.Append('<section class="band"><img src="' + (Esc (Img $EUR.imagine 'mare')) + '" alt="" loading="lazy"><div class="band__in"><p class="eyebrow eyebrow--gold eyebrow--sm">' + (Esc $EUR.eticheta) + '</p><h2 class="h-section">' + (Esc $EUR.titlu) + '</h2><p>' + (Esc $EUR.text) + '</p><a class="btn btn--light" href="' + (Esc $EUR.buton.link) + '">' + (Esc $EUR.buton.titlu) + '</a></div></section>')
# parteneri
[void]$m.Append('<section class="wrap partners" aria-label="Parteneri și acreditări">')
foreach ($pa in $NAV.parteneri) {
  $img = '<img src="' + (Esc (EncodePath (UrlPath $pa.imagine)).Replace('%2F', '/')) + '" alt="' + (Esc $pa.alt) + '" loading="lazy">'
  if ($pa.link) { [void]$m.Append('<a href="' + (Esc $pa.link) + '"' + $(if ($pa.link -match '^https?://') { ' rel="noopener"' } else { '' }) + '>' + $img + '</a>') } else { [void]$m.Append('<span>' + $img + '</span>') }
}
[void]$m.Append('</section>')
Write-Page '/' (Page-Html $SET.numeSite $SET.descriere '/' $m.ToString() '' '') $true (Get-Date)
Say 'Prima pagină scrisă'

# ---------------------------------------------------------------- pagini speciale
# contact
$c = $SET.contact
$m = New-Object Text.StringBuilder
[void]$m.Append((Crumbs @(, @('Contact', '/contact'))))
[void]$m.Append('<section class="wrap art-head art-head--plain"><div class="art-head__text"><p class="eyebrow">Suntem aici pentru elevi și părinți</p><h1 class="art-head__title">Contact</h1><p class="art-head__lead">' + (Esc $SET.numeSite) + ' – ROMÂNIA</p></div></section>')
[void]$m.Append('<div class="wrap layout"><div class="layout__main"><div class="contact-grid">')
[void]$m.Append('<div class="contact-card">' + (Icon 'pin' 30) + '<span class="meta-date">Adresa</span><p>' + (Esc $c.adresaCompleta) + '</p><a class="link-arrow" style="font-size:15px" href="' + (Esc $c.harta) + '" target="_blank" rel="noopener">Deschide harta ' + (Icon 'sageata' 16) + '</a></div>')
[void]$m.Append('<div class="contact-card">' + (Icon 'telefon' 30) + '<span class="meta-date">Secretariat</span><a href="tel:+4' + ($c.secretariat -replace '\D', '') + '">' + (Esc $c.secretariat) + '</a></div>')
[void]$m.Append('<div class="contact-card">' + (Icon 'telefon' 30) + '<span class="meta-date">Director</span><a href="tel:+4' + ($c.director -replace '\D', '') + '">' + (Esc $c.director) + '</a></div>')
[void]$m.Append('<div class="contact-card">' + (Icon 'fax' 30) + '<span class="meta-date">Fax</span><p>' + (Esc $c.fax) + '</p></div>')
[void]$m.Append('<div class="contact-card">' + (Icon 'mail' 30) + '<span class="meta-date">E-mail</span><a href="mailto:' + (Esc $c.email) + '">' + (Esc $c.email) + '</a></div>')
[void]$m.Append('<div class="contact-card">' + (Icon 'ceas' 30) + '<span class="meta-date">Program cu părinții</span><p>' + (($c.programParinti | ForEach-Object { Esc $_ }) -join '<br>') + '</p></div>')
[void]$m.Append('</div></div></div>')
Write-Page '/contact' (Page-Html 'Contact' ('Adresa, telefoanele și e-mailul ' + $SET.numeSite + '.') '/contact' $m.ToString() '/contact' '') $true

# informații publice
$IP = $NAV.informatiiPublice
$m = New-Object Text.StringBuilder
[void]$m.Append((Crumbs @(, @($IP.titlu, '/informatii-publice'))))
[void]$m.Append('<section class="wrap art-head art-head--plain"><div class="art-head__text"><p class="eyebrow">Transparență</p><h1 class="art-head__title">' + (Esc $IP.titlu) + '</h1><p class="art-head__lead">' + (Esc $IP.text) + '</p></div></section>')
[void]$m.Append('<div class="wrap layout layout--narrow" style="max-width:var(--wrap)"><div class="layout__main" style="max-width:none">')
foreach ($g in $IP.grupuri) { [void]$m.Append('<section><h2 class="block-title">' + (Esc $g.titlu) + '</h2>' + (PillLinks $g.linkuri) + '</section>') }
[void]$m.Append('</div></div>')
Write-Page '/informatii-publice' (Page-Html $IP.titlu $IP.text '/informatii-publice' $m.ToString() '' '') $true

# căutare
$m = New-Object Text.StringBuilder
[void]$m.Append((Crumbs @(, @('Căutare', '/cautare'))))
[void]$m.Append('<section class="wrap cat-head"><div class="cat-head__text"><p class="eyebrow">Tot site-ul</p><h1 class="cat-head__title">Caută</h1></div><form class="search-pill" role="search" action="/cautare" method="get">' + (Icon 'cauta' 18) + '<input id="search-q" type="search" name="q" placeholder="Ce cauți?" aria-label="Ce cauți?"><button type="submit">Caută</button></form></section>')
[void]$m.Append('<div class="wrap"><p class="search-status" id="search-status" role="status"></p><div class="search-results" id="search-results" data-index="/cautare/index.json"></div></div>')
Write-Page '/cautare' (Page-Html 'Căutare' 'Caută în paginile și articolele site-ului.' '/cautare' $m.ToString() '' '') $false
$json = ConvertTo-Json -InputObject $INDEX.ToArray() -Depth 4 -Compress
if ($BAZA) { $json = $json.Replace('"u":"/', '"u":"' + $BAZA + '/') }
[IO.File]::WriteAllText((Join-Path $OUT 'cautare\index.json'), $json, $utf8)

# pagina 404
$m = New-Object Text.StringBuilder
[void]$m.Append('<section class="wrap art-head art-head--plain" style="padding-top:72px"><div class="art-head__text"><p class="eyebrow">Eroare 404</p><h1 class="art-head__title">Pagina nu a fost găsită</h1><p class="art-head__lead">Este posibil ca pagina să fi fost mutată sau ștearsă. Caută ce aveai nevoie sau întoarce-te la prima pagină.</p>')
[void]$m.Append('<form class="search-pill" role="search" action="/cautare" method="get" style="max-width:560px">' + (Icon 'cauta' 18) + '<input type="search" name="q" placeholder="Ce cauți?" aria-label="Ce cauți?"><button type="submit">Caută</button></form><p><a class="btn btn--primary" href="/">Prima pagină</a></p></div></section><div style="height:96px"></div>')
$html404 = Page-Html 'Pagina nu a fost găsită' '' '/404' $m.ToString() '' ''
if (-not $GitHub) { $html404 = $html404.Replace('<head>', '<head><meta name="robots" content="noindex">') }
[IO.File]::WriteAllText((Join-Path $OUT '404.html'), (Fix-Urls $html404), $utf8)

# redirecționări
foreach ($r in $NAV.redirectionari) {
  $to = Esc $r.la
  $html = '<!doctype html><html lang="ro"><head><meta charset="utf-8"><title>Pagina s-a mutat</title><meta name="robots" content="noindex"><link rel="canonical" href="' + (Esc ($SITEURL + $r.la)) + '"><meta http-equiv="refresh" content="0; url=' + $to + '"></head><body><p>Pagina s-a mutat: <a href="' + $to + '">' + $to + '</a></p><script>location.replace("' + $to + '")</script></body></html>'
  Write-Page $r.de $html $false
}

# sitemap, robots, .htaccess
$sb = New-Object Text.StringBuilder
[void]$sb.Append('<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">')
foreach ($e in $SITEMAP) {
  [void]$sb.Append('<url><loc>' + (Esc ($SITEURL + $(if ($e.path -eq '/') { '/' } else { $e.path }))) + '</loc>')
  if ($e.lastmod) { [void]$sb.Append('<lastmod>' + $e.lastmod.ToString('yyyy-MM-dd') + '</lastmod>') }
  [void]$sb.Append('</url>')
}
[void]$sb.Append('</urlset>')
[IO.File]::WriteAllText((Join-Path $OUT 'sitemap.xml'), $sb.ToString(), $utf8)
if ($GitHub) {
  # copia de pe GitHub e doar pentru previzualizare: nu vrem să apară în Google
  [IO.File]::WriteAllText((Join-Path $OUT 'robots.txt'), "User-agent: *`nDisallow: /`n", $utf8)
  [IO.File]::WriteAllText((Join-Path $OUT '.nojekyll'), '', $utf8)
  # pagina care afișează PDF-urile din depozit (GitHub le trimite doar ca descărcare)
  $viewer = @'
<!doctype html><html lang="ro"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="robots" content="noindex"><title>Document</title><link rel="icon" href="/tema/img/favicon.png" type="image/png">
<style>
html,body{margin:0;height:100%}body{display:flex;flex-direction:column;font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;background:#f5f1ea;color:#1f1a17}
.bar{flex:none;display:flex;align-items:center;gap:12px;padding:10px 16px;background:#872825;color:#fff}
.bar__name{flex:1;min-width:0;font-weight:600;font-size:15px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.btn{flex:none;color:#fff;text-decoration:none;font-size:14px;font-weight:600;border:1px solid rgba(255,255,255,.55);border-radius:6px;padding:6px 12px}
.btn:hover{background:rgba(255,255,255,.12)}
.stare{max-width:520px;margin:14vh auto 0;padding:0 20px;text-align:center;font-size:16px;line-height:1.5}
.progres{height:8px;background:#e3d9cd;border-radius:4px;overflow:hidden;margin-top:14px}
.progres i{display:block;height:100%;width:0;background:#872825;transition:width .2s}
iframe{flex:1;width:100%;border:0;background:#525659}
body.lung{display:block;height:auto;background:#525659}.lung .bar{position:sticky;top:0;z-index:1}
.pagini{padding:8px}.pagina{position:relative;max-width:1000px;margin:0 auto 8px;background:#fff;box-shadow:0 1px 4px rgba(0,0,0,.4)}
.pagina canvas{position:absolute;top:0;left:0;width:100%;height:100%}
</style></head><body>
<div class="bar"><a class="btn" href="/">Site</a><span class="bar__name" id="nume">Document</span><a class="btn" id="descarca" href="#">Descarcă</a></div>
<div class="stare" id="stare"><p id="mesaj">Se încarcă documentul…</p><div class="progres" id="progres"><i id="bara"></i></div></div>
<script>
(function () {
  var DE_LA = '__FISDE__';
  var f = new URLSearchParams(location.search).get('f') || '';
  var mesaj = document.getElementById('mesaj'), bara = document.getElementById('bara'), progres = document.getElementById('progres');
  var dl = document.getElementById('descarca');
  function gata(text) { mesaj.textContent = text; progres.hidden = true; }
  var parti = f.split('/');
  if (!/\.pdf$/i.test(f) || parti.some(function (s) { return s === '' || s === '.' || s === '..'; })) { dl.hidden = true; gata('Documentul nu a fost găsit.'); return; }
  var nume = parti[parti.length - 1];
  var url = DE_LA + '/' + parti.map(encodeURIComponent).join('/');
  document.getElementById('nume').textContent = nume;
  document.title = nume;
  dl.href = url;

  var PDFJS = 'https://cdn.jsdelivr.net/npm/pdfjs-dist@5.7.284/build/';
  function cuPdfJs(blob) {
    mesaj.textContent = 'Se pregătește documentul…';
    return Promise.all([import(PDFJS + 'pdf.min.mjs'), blob.arrayBuffer()]).then(function (r) {
      r[0].GlobalWorkerOptions.workerSrc = PDFJS + 'pdf.worker.min.mjs';
      return r[0].getDocument({ data: new Uint8Array(r[1]) }).promise;
    }).then(function (doc) {
      return doc.getPage(1).then(function (p1) {
        var v1 = p1.getViewport({ scale: 1 });
        var dpr = Math.min(window.devicePixelRatio || 1, 2.5);
        document.getElementById('stare').remove();
        document.body.classList.add('lung');
        var cont = document.createElement('div'); cont.className = 'pagini';
        document.body.appendChild(cont);
        // se desenează doar paginile din apropierea ecranului; celelalte se golesc, ca telefonul să nu rămână fără memorie
        function goleste(el) {
          if (el.sarcina) { el.sarcina.cancel(); el.sarcina = null; }
          var c = el.querySelector('canvas'); if (c) { c.remove(); }
        }
        function deseneaza(el) {
          doc.getPage(el.nr).then(function (p) {
            if (!el.vizibila) { return; }
            goleste(el);
            var v = p.getViewport({ scale: 1 });
            el.style.aspectRatio = v.width + ' / ' + v.height;
            var vs = p.getViewport({ scale: el.clientWidth / v.width * dpr });
            var c = document.createElement('canvas');
            c.width = Math.floor(vs.width); c.height = Math.floor(vs.height);
            el.appendChild(c);
            el.sarcina = p.render({ canvasContext: c.getContext('2d'), viewport: vs });
            el.sarcina.promise.catch(function () {});
          });
        }
        var obs = new IntersectionObserver(function (intrari) {
          intrari.forEach(function (it) {
            var el = it.target;
            if (it.isIntersecting && !el.vizibila) { el.vizibila = true; deseneaza(el); }
            else if (!it.isIntersecting && el.vizibila) { el.vizibila = false; goleste(el); }
          });
        }, { rootMargin: '150% 0px' });
        for (var i = 1; i <= doc.numPages; i++) {
          var el = document.createElement('div');
          el.className = 'pagina'; el.nr = i; el.setAttribute('aria-label', 'Pagina ' + i);
          el.style.aspectRatio = v1.width + ' / ' + v1.height;
          cont.appendChild(el); obs.observe(el);
        }
      });
    });
  }
  fetch(url).then(function (r) {
    if (!r.ok) { throw new Error(r.status); }
    var total = +r.headers.get('Content-Length') || 0, primit = 0, bucati = [], cititor = r.body.getReader();
    function citeste() {
      return cititor.read().then(function (x) {
        if (x.done) { return; }
        bucati.push(x.value); primit += x.value.length;
        if (total) {
          bara.style.width = (100 * primit / total).toFixed(1) + '%';
          mesaj.textContent = 'Se încarcă documentul: ' + Math.round(100 * primit / total) + '% din ' + (total / 1048576).toFixed(1).replace('.', ',') + ' MB';
        }
        return citeste();
      });
    }
    return citeste().then(function () { return new Blob(bucati, { type: 'application/pdf' }); });
  }).then(function (blob) {
    var adresa = URL.createObjectURL(blob);
    dl.href = adresa; dl.setAttribute('download', nume);
    // pe calculator, browserul afișează singur PDF-ul; pe telefon, paginile le desenează PDF.js
    var mobil = /Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent) || (navigator.maxTouchPoints > 1 && /Macintosh/.test(navigator.userAgent));
    if (navigator.pdfViewerEnabled && !mobil) {
      document.getElementById('stare').remove();
      var fr = document.createElement('iframe'); fr.title = nume; fr.src = adresa;
      document.body.appendChild(fr);
      return;
    }
    return cuPdfJs(blob).catch(function () { gata('Browserul nu poate afișa PDF-ul aici. Apasă „Descarcă”.'); });
  }).catch(function (e) {
    if (e && e.message === '404') { dl.hidden = true; gata('Documentul nu a fost găsit.'); }
    else { gata('Documentul nu a putut fi încărcat. Încearcă butonul „Descarcă”.'); }
  });
})();
</script></body></html>
'@
  [void][IO.Directory]::CreateDirectory((Join-Path $OUT 'document'))
  [IO.File]::WriteAllText((Join-Path $OUT 'document\index.html'), (Fix-Urls $viewer.Replace('__FISDE__', $FISDE)), $utf8)
} else {
  [IO.File]::WriteAllText((Join-Path $OUT 'robots.txt'), "User-agent: *`nAllow: /`nSitemap: $SITEURL/sitemap.xml`n", $utf8)
}
$fav = Join-Path $TEMA 'img\favicon.png'
if (Test-Path $fav) { Copy-Item $fav (Join-Path $OUT 'favicon.ico') -Force }
$ht = @'
# Setări pentru servere Apache (cele mai multe găzduiri din România)
AddDefaultCharset UTF-8
Options -Indexes
DirectoryIndex index.html
ErrorDocument 404 /404.html
<IfModule mod_mime.c>
  AddType image/svg+xml .svg
  AddType application/json .json
</IfModule>
<IfModule mod_expires.c>
  ExpiresActive On
  ExpiresByType text/css "access plus 30 days"
  ExpiresByType application/javascript "access plus 30 days"
  ExpiresByType image/jpeg "access plus 30 days"
  ExpiresByType image/png "access plus 30 days"
  ExpiresByType image/svg+xml "access plus 30 days"
  ExpiresByType application/pdf "access plus 7 days"
  ExpiresByType text/html "access plus 10 minutes"
</IfModule>
<IfModule mod_deflate.c>
  AddOutputFilterByType DEFLATE text/html text/css application/javascript application/json image/svg+xml
</IfModule>
'@
[IO.File]::WriteAllText((Join-Path $OUT '.htaccess'), $ht.Replace("`r`n", "`n"), $utf8)
Say ("Sitemap: {0} adrese" -f $SITEMAP.Count)

# ---------------------------------------------------------------- fișierele (PDF-uri, poze originale)
if (-not $FaraFisiere) {
  if (-not ('Cnva.NativeLink' -as [type])) {
    Add-Type -Namespace 'Cnva' -Name 'NativeLink' -MemberDefinition '[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool CreateHardLink(string lpFileName, string lpExistingFileName, IntPtr lpSecurityAttributes);'
  }
  $linked = 0; $copied = 0; $removed = 0
  foreach ($fr in $FILE_ROOTS) {
    if (-not (Test-Path $fr.dir)) { continue }
    # GitHub Pages are limită de 1 GB: din fișierele vechi intră doar pozele legate direct (ex. siglele partenerilor)
    $doar = $GitHub -and $fr.url -eq '/sites/default/files/'
    $dstRoot = Join-Path $OUT $fr.out
    $keep = @{}
    foreach ($f in [IO.Directory]::EnumerateFiles($fr.dir, '*', [IO.SearchOption]::AllDirectories)) {
      if ([IO.Path]::GetFileName($f).StartsWith('.')) { continue }
      if ($doar -and -not $GHLOCAL.ContainsKey($f)) { continue }
      $keep[$f.Substring($fr.dir.Length).TrimStart('\').ToLowerInvariant()] = $true
      $dst = Join-Path $dstRoot $f.Substring($fr.dir.Length).TrimStart('\')
      if ([IO.File]::Exists($dst)) {
        if ((New-Object IO.FileInfo $dst).Length -eq (New-Object IO.FileInfo $f).Length) { continue }
        [IO.File]::Delete($dst)
      }
      [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dst))
      if ([Cnva.NativeLink]::CreateHardLink($dst, $f, [IntPtr]::Zero)) { $linked++ } else { [IO.File]::Copy($f, $dst, $true); $copied++ }
    }
    # fișierele scoase din sursă dispar și din site
    if (Test-Path $dstRoot) {
      foreach ($d in [IO.Directory]::GetFiles($dstRoot, '*', [IO.SearchOption]::AllDirectories)) {
        if (-not $keep.ContainsKey($d.Substring($dstRoot.Length).TrimStart('\').ToLowerInvariant())) { [IO.File]::Delete($d); $removed++ }
      }
    }
  }
  Say ("Fișiere legate în site: {0} noi (copiate: {1}, scoase: {2})" -f $linked, $copied, $removed)
}

# ---------------------------------------------------------------- imagini micșorate
if (-not $FaraImagini) {
  $todo = New-Object System.Collections.Generic.List[object]
  foreach ($kv in $IMGJOBS.GetEnumerator()) {
    $src = $kv.Key
    $srcTime = [IO.File]::GetLastWriteTimeUtc($src)
    # pe GitHub, fișierele descărcate au mereu data de azi; pozele vechi nu se schimbă, deci păstrăm ce e deja micșorat
    $frozen = $GitHub -and -not $kv.Value.rel.StartsWith('noi/')
    $targets = @()
    foreach ($size in $kv.Value.sizes.Keys) {
      $dst = Join-Path $OUT ('img\' + $size + '\' + $kv.Value.rel.Replace('/', '\'))
      if ([IO.File]::Exists($dst) -and ($frozen -or [IO.File]::GetLastWriteTimeUtc($dst) -ge $srcTime)) { continue }
      $targets += , @($dst, $SIZES[$size])
    }
    if ($targets.Count) { $todo.Add(@{ src = $src; targets = $targets }) }
  }
  Say ("Imagini de pregătit: {0} (din {1} folosite)" -f $todo.Count, $IMGJOBS.Count)
  if ($todo.Count) {
    $worker = {
      param([string]$src, [object[]]$targets)
      Add-Type -AssemblyName System.Drawing
      foreach ($t in $targets) { [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($t[0])) }
      $img = $null
      try { $img = [System.Drawing.Image]::FromFile($src) }
      catch { foreach ($t in $targets) { [IO.File]::Copy($src, $t[0], $true) }; return "nu am putut citi imaginea (am copiat-o neschimbată): $src" }
      try {
        $rot = 1
        if ($img.PropertyIdList -contains 274) {
          $rot = [int]$img.GetPropertyItem(274).Value[0]
          switch ($rot) {
            2 { $img.RotateFlip([System.Drawing.RotateFlipType]::RotateNoneFlipX) }
            3 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate180FlipNone) }
            4 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate180FlipX) }
            5 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate90FlipX) }
            6 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate90FlipNone) }
            7 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate270FlipX) }
            8 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate270FlipNone) }
          }
        }
        $isPng = $src.ToLowerInvariant().EndsWith('.png')
        $enc = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
        $ep = New-Object System.Drawing.Imaging.EncoderParameters(1)
        $ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]82)
        foreach ($t in $targets) {
          $dst = [string]$t[0]; $max = [int]$t[1]
          if ($img.Width -le $max -and $rot -le 1) { [IO.File]::Copy($src, $dst, $true); continue }
          $w = [Math]::Min($max, $img.Width); $h = [int][Math]::Max(1, [Math]::Round($img.Height * $w / $img.Width))
          $bmp = New-Object System.Drawing.Bitmap $w, $h
          $g = [System.Drawing.Graphics]::FromImage($bmp)
          $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
          $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
          $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
          if (-not $isPng) { $g.Clear([System.Drawing.Color]::White) }
          $attr = New-Object System.Drawing.Imaging.ImageAttributes
          $attr.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
          $g.DrawImage($img, (New-Object System.Drawing.Rectangle 0, 0, $w, $h), 0, 0, $img.Width, $img.Height, [System.Drawing.GraphicsUnit]::Pixel, $attr)
          $g.Dispose(); $attr.Dispose()
          if ($isPng) { $bmp.Save($dst, [System.Drawing.Imaging.ImageFormat]::Png) } else { $bmp.Save($dst, $enc, $ep) }
          $bmp.Dispose()
        }
      } catch {
        foreach ($t in $targets) { if (-not [IO.File]::Exists($t[0])) { try { [IO.File]::Copy($src, $t[0], $true) } catch {} } }
        return "eroare la $src : $($_.Exception.Message)"
      } finally { if ($img) { $img.Dispose() } }
      return $null
    }
    $threads = [Math]::Max(2, [Math]::Min(12, [Environment]::ProcessorCount - 2))
    if ($GitHub) { $threads = [Math]::Max(2, [Environment]::ProcessorCount) }   # pe serverele GitHub nu lucrează nimeni altcineva
    $pool = [runspacefactory]::CreateRunspacePool(1, $threads)
    $pool.Open()
    $running = New-Object System.Collections.Generic.List[object]
    foreach ($j in $todo) {
      $ps = [powershell]::Create()
      [void]$ps.AddScript($worker).AddArgument($j.src).AddArgument($j.targets)
      $ps.RunspacePool = $pool
      $running.Add(@{ ps = $ps; h = $ps.BeginInvoke() })
    }
    $done = 0
    foreach ($r in $running) {
      $res = $r.ps.EndInvoke($r.h)
      foreach ($x in $res) { if ($x) { Warn ([string]$x) } }
      $r.ps.Dispose()
      $done++
      if ($done % 250 -eq 0) { Say ("  imagini: {0}/{1}" -f $done, $todo.Count) }
    }
    $pool.Close()
    Say ("Imagini pregătite: {0}" -f $todo.Count)
  }
}

# ---------------------------------------------------------------- gata
if ($MISSOLD -gt 0) { Warn ('{0} legături spre fișiere vechi (/sites/default/files/...) care lipsesc — erau stricate și pe site-ul vechi' -f $MISSOLD) }
if ($WARN.Count) {
  Write-Host ''
  Write-Host ('Atenționări ({0}):' -f $WARN.Count)
  $WARN | Select-Object -First 40 | ForEach-Object { Write-Host ('  - ' + $_) }
  if ($WARN.Count -gt 40) { Write-Host ('  ... și încă {0}' -f ($WARN.Count - 40)) }
}
Say ('Gata. Site-ul este în ' + $OUT)
