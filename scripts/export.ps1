$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\classify.ps1"
$outDir = Join-Path $PSScriptRoot '..\site'; New-Item -ItemType Directory -Force $outDir | Out-Null

$months = @{ 'enero'=1;'febrero'=2;'marzo'=3;'abril'=4;'mayo'=5;'junio'=6;'julio'=7;'agosto'=8;'septiembre'=9;'octubre'=10;'noviembre'=11;'diciembre'=12 }
$dayNum = @{ 'lunes'=1;'martes'=2;'miércoles'=3;'jueves'=4;'viernes'=5;'sábado'=6;'domingo'=0 }
$dayOrder = @('lunes','martes','miércoles','jueves','viernes','sábado','domingo')
# Año de un mes de la agenda: el más cercano a hoy (la agenda abarca unos meses hacia adelante y atrás)
$ref = Get-Date
function Year-Of($m){ $y = $ref.Year; $diff = $m - $ref.Month; if($diff -gt 6){ $y-- } elseif($diff -lt -6){ $y++ }; return $y }

function Parse-Days($txt){
  if(-not $txt -or $txt -match 'Todos'){ return @(0..6) }
  $set = @{}
  $t = $txt.ToLower()
  foreach($tok in ($t -split ',| y ')){
    $tok = $tok.Trim(); if(-not $tok){ continue }
    if($tok -match '^(\S+) a (\S+)$'){
      $a = $dayOrder.IndexOf($Matches[1]); $b = $dayOrder.IndexOf($Matches[2])
      if($a -ge 0 -and $b -ge 0){ for($i=$a;$i -le $b;$i++){ $set[$dayNum[$dayOrder[$i]]] = 1 } }
    } elseif($dayNum.ContainsKey($tok)){ $set[$dayNum[$tok]] = 1 }
  }
  if($set.Count -eq 0){ return @(0..6) }
  return @($set.Keys)
}

$out = @()
$nodate = @()
for($k=0;$k -lt $d.Count;$k++){
  $e = $d[$k]; $r = $rows[$k]
  $dates = New-Object System.Collections.Generic.SortedSet[string]
  if($e.DatetimeISO){ foreach($x in ($e.DatetimeISO -split ' ; ')){ if($x.Length -ge 10){ [void]$dates.Add($x.Substring(0,10)) } } }
  if($e.Recurrencia){
    $rules = $e.Recurrencia -split ' ; '
    $diasL = @(if($e.Dias){ $e.Dias -split ' ; ' })
    for($i=0;$i -lt $rules.Count;$i++){
      $m = [regex]::Match($rules[$i],'DEL (\d+)(?: DE (\S+))? AL (\d+) DE (\S+)')
      if(-not $m.Success){ continue }
      $em = $months[$m.Groups[4].Value.ToLower()]; $sm = if($m.Groups[2].Success){ $months[$m.Groups[2].Value.ToLower()] } else { $em }
      $sy = Year-Of $sm; $ey = $sy; if($em -lt $sm){ $ey = $sy + 1 }
      $s = Get-Date -Year $sy -Month $sm -Day ([int]$m.Groups[1].Value) -Hour 12 -Minute 0 -Second 0
      $en = Get-Date -Year $ey -Month $em -Day ([int]$m.Groups[3].Value) -Hour 12 -Minute 0 -Second 0
      $days = Parse-Days $(if($diasL.Count -eq $rules.Count){ $diasL[$i] } elseif($diasL.Count -gt 0){ $diasL[0] } else { '' })
      for($c=$s; $c -le $en; $c=$c.AddDays(1)){ if($days -contains [int]$c.DayOfWeek){ [void]$dates.Add($c.ToString('yyyy-MM-dd')) } }
    }
  }
  if($dates.Count -eq 0){ $nodate += $e.Titulo; continue }
  $hp = Parse-Hours $r[5]
  $h = $null; if($hp.starts.Count -gt 0){ $h = ($hp.starts | Measure-Object -Minimum).Minimum }
  $noct = if($r[6] -like 'Sí*'){ 'si' } elseif($r[6] -like 'Parcial*'){ 'parcial' } elseif($r[6] -eq 'No'){ 'no' } else { 'sin' }
  $pub = switch($r[7]){ 'Probable' {'probable'} 'Dudoso' {'dudoso'} default {'no'} }
  $desc = $r[12]; if($desc.Length -gt 900){ $desc = $desc.Substring(0,900).TrimEnd() + '…' }
  $out += [pscustomobject][ordered]@{
    id=$k; titulo=$e.Titulo; categoria=$r[1]; distrito=$r[2]; periodo=$r[3]; dias=$r[4]; horario=$r[5]; hora=$h
    nocturno=$noct; publico=$pub; motivo=$r[8]; lugar=$r[9]; direccion=$r[10]; costo=$r[11]; descripcion=$desc; web=$r[13]
    lat=$r[14]; lon=$r[15]; como=$r[16]; mapa=$r[17]; url=$r[18]; fechas=@($dates)
  }
}
$json = $out | ConvertTo-Json -Depth 5 -Compress
# una línea por evento: convertir array a líneas
$items = $out | ForEach-Object { $_ | ConvertTo-Json -Depth 5 -Compress }
$text = "[`n" + ($items -join ",`n") + "`n]"
if($out.Count -lt 20){ throw "Solo $($out.Count) eventos con fecha; se cancela." }
[IO.File]::WriteAllText("$outDir\eventos.json",$text,(New-Object Text.UTF8Encoding($false)))
$meta = '{"actualizado":"' + (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') + '","eventos":' + $out.Count + '}'
[IO.File]::WriteAllText("$outDir\meta.json",$meta,(New-Object Text.UTF8Encoding($false)))
Write-Host "eventos con fecha: $($out.Count) ; sin fecha: $($nodate.Count)"; $nodate
(Get-Item "$outDir\eventos.json").Length
