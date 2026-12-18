$ErrorActionPreference = 'Stop'
$src = Join-Path $PSScriptRoot '..\data\raw.json'
$d = Get-Content $src -Raw -Encoding UTF8 | ConvertFrom-Json
$inv = [Globalization.CultureInfo]::InvariantCulture

$publicRx = '(?i)\b(plaza|calle|costanera|monumento|ribera|bulevar|boulevard|peatonal|paseo del siglo|isla de los inventos|parque|patio c[ií]vico|v[ií]a p[uú]blica|playón|anfiteatro)\b'
$indoorRx = '(?i)(museo|teatro|biblioteca|cine |centro cultural|centro de salud|centro municipal|centro cuidar|secretar[ií]a|sociedad|\bbar\b|burana|galp[oó]n|estaci[oó]n|ente tur|\bcec\b|centro de expresiones|aduana|fontanarrosa|casa del tango|macro|interior|escuela|club|sala |auditorio)'
$airRx = '(?i)(al aire libre|a cielo abierto|patio c[ií]vico|espacio p[uú]blico|en la calle|v[ií]a p[uú]blica)'

function Parse-Hours($txt){
  # devuelve @{start=;end=} (horas decimales) a partir de textos tipo "De 16 a 20 horas", "20 horas", "DE 10 a 20 horas"
  $starts=@(); $ends=@()
  foreach($part in ($txt -split ' ; ')){
    $nums = [regex]::Matches($part,'(\d{1,2})(?:[:.](\d{2}))?') | ForEach-Object { [double]$_.Groups[1].Value + $(if($_.Groups[2].Success){ [double]$_.Groups[2].Value/60 } else {0}) }
    if($nums.Count -eq 0){ continue }
    $s = $nums[0]; $e = $nums[$nums.Count-1]
    if($nums.Count -gt 1 -and $e -le 5){ $e += 24 }
    $starts += $s; if($nums.Count -gt 1){ $ends += $e } else { $ends += $s }
  }
  return @{ starts=$starts; ends=$ends }
}

$rows = @()
foreach($e in $d){
  $fecha = if($e.Fechas){ $e.Fechas } else { $e.Recurrencia }
  $dias  = $e.Dias
  $horaTxt = if($e.Horario){ $e.Horario } else { $e.HorarioRecurrente }
  $horaTxt = ($horaTxt -replace ' ; a ',' a ')
  # nocturno
  $hp = Parse-Hours $horaTxt
  $noct = 'Sin horario'
  if($hp.starts.Count -gt 0){
    $maxS = ($hp.starts | Measure-Object -Maximum).Maximum
    $maxE = ($hp.ends | Measure-Object -Maximum).Maximum
    if($maxS -ge 19){ $noct = 'Sí (inicia 19 hs o más)' }
    elseif($maxE -gt 19){ $noct = 'Parcial (termina después de las 19 hs)' }
    else { $noct = 'No' }
  }
  # espacio público
  $lugarTxt = "$($e.Lugar) $($e.Direccion)"
  $pub = ''; $motivo = ''
  $pm = [regex]::Match($lugarTxt,$publicRx); $im = [regex]::Match($lugarTxt,$indoorRx)
  $titleHit = [regex]::Match($e.Titulo,'(?i)\b(plaza|calle recreativa|costanera|parque)\b')
  if($pm.Success -and -not $im.Success){ $pub='Probable'; $motivo="lugar: '$($pm.Value)'" }
  elseif($pm.Success -and $im.Success){ $pub='Dudoso'; $motivo="lugar mixto: '$($pm.Value)' / '$($im.Value.Trim())'" }
  elseif($im.Success){
    if($e.Descripcion -match $airRx){ $pub='Dudoso'; $motivo="lugar cerrado ('$($im.Value.Trim())') pero la descripción menciona '$($Matches[1])'" }
    else { $pub='Probablemente no'; $motivo="lugar: '$($im.Value.Trim())'" }
  }
  elseif($titleHit.Success){ $pub='Probable'; $motivo="título: '$($titleHit.Value)'" }
  elseif($e.Lugar -and -not $e.Direccion -and $e.Lugar -match ' y |Callao|Av\.|Avenida|Calle'){ $pub='Dudoso'; $motivo='lugar eventual (esquina/dirección), verificar' }
  elseif($e.Descripcion -match $airRx){ $pub='Probable'; $motivo="descripción: '$($Matches[1])'" }
  else { $pub='Dudoso'; $motivo='sin datos suficientes' }
  $lat=$null;$lon=$null
  if($e.Lat){ $lat=[double]::Parse($e.Lat,$inv) }; if($e.Lon){ $lon=[double]::Parse($e.Lon,$inv) }
  $desc = $e.Descripcion; if($desc.Length -gt 3000){ $desc = $desc.Substring(0,3000)+'…' }
  $dist = $e.Distrito; if(-not $dist){ $dist='' }
  $cat = $e.Categoria; if($e.EtiquetasExtra -and $e.EtiquetasExtra -notmatch [regex]::Escape($cat)){ $cat = "$cat; $($e.EtiquetasExtra)" }
  $rows += ,@($e.Titulo,$cat,$dist,$fecha,$dias,$horaTxt,$noct,$pub,$motivo,$e.Lugar,$e.Direccion,$e.Costo,$desc,$e.Web,$lat,$lon,$e.ComoLlego,$e.Mapa,$e.URL)
}
