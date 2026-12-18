$ErrorActionPreference = 'Stop'
$base = 'https://www.rosario.gob.ar'
$out  = Join-Path $PSScriptRoot '..\data'
New-Item -ItemType Directory -Force $out | Out-Null
$wc = New-Object System.Net.WebClient
$wc.Encoding = [System.Text.Encoding]::UTF8
$wc.Headers.Add('User-Agent','Mozilla/5.0 (compatible; agenda-nocturna-rosario; +https://github.com/RST5150/agenda-nocturna-rosario)')
function Get-Html($url) { for($i=0;$i -lt 3;$i++){ try { return $wc.DownloadString($url) } catch { Start-Sleep -Milliseconds 700 } }; return $null }

$tags = [ordered]@{ 327='Deporte';330='Música';331='Muestras';333='Teatro';335='Infancias';337='Cine';345='Personas mayores';368='Norte';369='Sur';370='Sudoeste';371='Oeste';372='Noroeste';373='Centro';418='Mil días' }
$distritos = @('Norte','Sur','Sudoeste','Oeste','Noroeste','Centro')
$nav = @('agenda','mapa-lugar','buscar')

$slugs = @{}   # slug -> @{cats=set; dist=set}
function Add-Slugs($html, $tagName) {
  $m = [regex]::Matches($html, 'href="/inicio/([^"/?#]+)"')
  foreach($x in $m){
    $s = $x.Groups[1].Value
    if($nav -contains $s){ continue }
    if(-not $slugs.ContainsKey($s)){ $slugs[$s] = @{ cats=@(); dist=@() } }
    if($tagName){
      if($distritos -contains $tagName){ if($slugs[$s].dist -notcontains $tagName){ $slugs[$s].dist += $tagName } }
      else { if($slugs[$s].cats -notcontains $tagName){ $slugs[$s].cats += $tagName } }
    }
  }
}
Add-Slugs (Get-Html "$base/inicio/agenda") $null
foreach($t in $tags.Keys){
  $p = 0
  while($true){
    $h = Get-Html "$base/inicio/agenda/buscar?etiquetas%5B$t%5D=$t&page=$p"
    if(-not $h){ break }
    $before = $slugs.Count
    Add-Slugs $h $tags[$t]
    $hasNext = $h -match "page=$($p+1)"
    if(-not $hasNext){ break }
    $p++
  }
  Write-Host "tag $t $($tags[$t]) -> total slugs $($slugs.Count)"
}

function Strip($s){ $s = [regex]::Replace($s,'<script.*?</script>','',[System.Text.RegularExpressions.RegexOptions]::Singleline); $s = [regex]::Replace($s,'<svg.*?</svg>','',[System.Text.RegularExpressions.RegexOptions]::Singleline); $s = $s -replace '<br\s*/?>',' ' -replace '</p>',"`n"; $s = [regex]::Replace($s,'<[^>]+>',''); $s = [System.Net.WebUtility]::HtmlDecode($s); $s = $s -replace '[ \t\u00A0]+',' ' -replace '\s*\n\s*',"`n"; return $s.Trim() }

$rows = New-Object System.Collections.ArrayList
$i = 0
foreach($s in $slugs.Keys){
  $i++
  $url = "$base/inicio/$s"
  $h = Get-Html $url
  if(-not $h){ Write-Host "FAIL $s"; continue }
  if($h -notmatch 'cuando-fechas'){ continue }
  $mainStart = $h.IndexOf('<main'); $mainEnd = $h.IndexOf('</main>')
  if($mainStart -ge 0 -and $mainEnd -gt $mainStart){ $main = $h.Substring($mainStart, $mainEnd-$mainStart) } else { $main = $h }
  $title = ''; if($main -match '(?s)<h1[^>]*>(.*?)</h1>'){ $title = Strip $Matches[1] }
  $cat = ''; if($main -match '(?s)etiqueta-actividad">\s*<a[^>]*>(.*?)</a>'){ $cat = Strip $Matches[1] }
  # bloque Cuándo y dónde (segunda aparición completa)
  $idx = $main.IndexOf('Cuándo y dónde'); if($idx -lt 0){ $idx = 0 }
  $seg = $main.Substring($idx)
  $times = [regex]::Matches($seg,'(?s)<time datetime="([^"]+)">(.*?)</time>')
  $fechas = @(); $horas = @(); $dts = @()
  $seen = @{}
  foreach($t in $times){
    $inner = $t.Groups[2].Value
    $f = ''; if($inner -match '(?s)class="fecha[^"]*">(.*?)</div>'){ $f = (Strip ($Matches[1] -replace '<span>',' (' -replace '</span>',')')) -replace '\s+',' ' }
    $hh = ''; $hm = [regex]::Matches($inner,'(?s)class="hora[^"]*">(.*?)</span>'); foreach($q in $hm){ $hh += ((Strip $q.Groups[1].Value) + ' ') }
    $key = $t.Groups[1].Value + '|' + $f + '|' + $hh
    if($seen.ContainsKey($key)){ continue }; $seen[$key]=1
    $dts += $t.Groups[1].Value
    if($f){ $fechas += $f }; if($hh.Trim()){ $horas += $hh.Trim() }
  }
  $rules = [regex]::Matches($seg,"(?s)class='rule-text'>(.*?)</div>")
  $rf=@();$rd=@();$rh=@(); $rseen=@{}
  foreach($r in $rules){
    $rt = $r.Groups[1].Value
    $a=''; if($rt -match "(?s)rule-fechas'>(.*?)</span>"){ $a=(Strip $Matches[1]) -replace '\s+',' ' }
    $b=''; if($rt -match "(?s)rule-dias'>(.*?)</span>"){ $b=(Strip $Matches[1]) -replace '\s+',' ' }
    $c=''; if($rt -match "(?s)rule-hora'>(.*?)</span>"){ $c=(Strip $Matches[1]) -replace '\s+',' ' }
    $k="$a|$b|$c"; if($rseen.ContainsKey($k)){continue}; $rseen[$k]=1
    if($a){$rf+=$a}; if($b){$rd+=$b}; if($c){$rh+=$c}
  }
  $lugares = [regex]::Matches($seg,'(?s)title-lugar">(.*?)</p>')
  $dirs = [regex]::Matches($seg,'(?s)direccion-lugar">(.*?)</p>')
  $lug = ($lugares | ForEach-Object { Strip $_.Groups[1].Value } | Select-Object -Unique) -join ' | '
  $dir = ($dirs | ForEach-Object { Strip $_.Groups[1].Value } | Select-Object -Unique) -join ' | '
  if(-not $lug){ $ev = [regex]::Matches($seg,'(?s)field_lugar_eventual">(.*?)</div>'); $lug = (($ev | ForEach-Object { (Strip $_.Groups[1].Value) } | Select-Object -Unique) -join ' | ') }
  $lat=''; $lon=''; $como=''
  if($seg -match 'href="(https://comollego[^"]*?/(-?\d+\.\d+),(-?\d+\.\d+)/[^"]*)"'){ $como=$Matches[1]; $lat=$Matches[2]; $lon=$Matches[3] }
  $mapa=''; if($seg -match 'href="(https://www\.rosario\.gob\.ar/inicio/mapa-lugar/\d+)"'){ $mapa=$Matches[1] }
  $costo=''; if($seg -match '(?s)entrada-actividad.*?<b>(.*?)</b>'){ $costo = (Strip $Matches[1]) -replace '\s+',' ' }
  # descripción: párrafos tras el bloque lugar
  $descStart = $seg.IndexOf('</actividad>');
  $lastLug = $seg.LastIndexOf('entrada-actividad')
  $descHtml = if($lastLug -ge 0){ $seg.Substring($lastLug) } else { $seg }
  $eEnd = $descHtml.IndexOf('etiquetas-secundarias'); if($eEnd -gt 0){ $descHtml = $descHtml.Substring(0,$eEnd) }
  $dpos = $descHtml.IndexOf('</b>'); if($dpos -ge 0){ $descHtml = $descHtml.Substring($dpos) }
  $desc = Strip $descHtml
  $webs = [regex]::Matches($desc,'(https?://\S+|www\.\S+)') | ForEach-Object { $_.Value.TrimEnd('.',',',')') } | Select-Object -Unique
  $row = [pscustomobject]@{
    Titulo=$title; Categoria=$cat; EtiquetasExtra=($slugs[$s].cats -join ', '); Distrito=($slugs[$s].dist -join ', ')
    Fechas=($fechas -join ' ; '); DatetimeISO=($dts -join ' ; '); Horario=($horas -join ' ; ')
    Recurrencia=($rf -join ' ; '); Dias=($rd -join ' ; '); HorarioRecurrente=($rh -join ' ; ')
    Lugar=$lug; Direccion=$dir; Lat=$lat; Lon=$lon; Costo=$costo
    Descripcion=$desc; Web=($webs -join ' '); ComoLlego=$como; Mapa=$mapa; URL=$url
  }
  [void]$rows.Add($row)
  if($i % 10 -eq 0){ Write-Host "$i / $($slugs.Count)" }
  Start-Sleep -Milliseconds 250
}
if($rows.Count -lt 20){ throw "Solo se extrajeron $($rows.Count) eventos; se cancela para no publicar datos incompletos." }
$rows | ConvertTo-Json -Depth 4 | Out-File "$out\raw.json" -Encoding utf8
Write-Host "eventos: $($rows.Count)"
