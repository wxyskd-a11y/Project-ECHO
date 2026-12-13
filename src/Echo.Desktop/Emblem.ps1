# Vector mark in a 224-unit square. Small sizes get a coarser sampling grid.
function New-EchoMark([switch]$Compact) {
    $art=[Windows.Media.DrawingGroup]::new()
    $dc=$art.Open()
    $dc.DrawRectangle([Windows.Media.Brushes]::Transparent,$null,[Windows.Rect]::new(0,0,224,224))
    $converter=[Windows.Media.BrushConverter]::new()
    $ring=$converter.ConvertFromString('#AB906343')
    $core=$converter.ConvertFromString('#FF934E')
    $palette=if($Compact) { '#F9A767','#F4A662','#EC904E' } else { '#B27646','#CC8A51','#A86838' }
    $inks=@($palette | ForEach-Object {$converter.ConvertFromString($_)})
    $rotate=[Windows.Media.RotateTransform]::new(30,112,112)
    $dc.PushTransform([Windows.Media.RotateTransform]::new(24,112,112))
    for ($i=0; $i -lt 12; $i++) {
        $long=$i%2 -eq 0
        $rows=if($Compact){if($long){7}else{5}}else{if($long){16}else{13}}
        $pitch=if($Compact){10.2}else{4.5}
        for ($row=0;$row -lt $rows;$row++) {
            $dist=if($Compact){22+$pitch*$row}else{16+$pitch*$row}
            $half=if($Compact){if ($row -lt 2 -or ($long -and $i%6 -eq 0)){0}else{0.5}}elseif ($long -and $i%6 -eq 0){1}elseif ($row -le 2 -or $row -eq $rows-1){1}elseif ($row -le 6){1.5}else{2}
            for ($col=-$half; $col -le $half; $col++) {
                $x=112+$dist
                $y=112+$col*$pitch
                $ink=$inks[($row+$i+[int]($col+2))%3]
                $dc.DrawEllipse($ink,$null,[Windows.Point]::new($x,$y),$pitch*.39,$pitch*.36)
            }
        }
        $dc.DrawEllipse($core,$null,[Windows.Point]::new(118,112),8,1.65)
        $dc.PushTransform($rotate)
    }
    for ($i=0;$i -lt 13;$i++) {$dc.Pop()}
    $count=if ($Compact){44}else{112}
    $r=if ($Compact){2.45}else{1.22}
    for($i=0;$i -lt $count;$i++) {
        if ($i%($count/4) -lt 2) {continue}
        $a=$i*2*[Math]::PI/$count
        $dc.DrawEllipse($ring,$null,[Windows.Point]::new((112+102*[Math]::Cos($a)),(112+102*[Math]::Sin($a))),$r,$r)
    }
    $dc.Close()
    $art.Freeze()
    return [Windows.Media.DrawingImage]::new($art)
}
$mark=New-EchoMark -Compact
$window.FindName('StationMark').Source=$mark
$lounge.FindName('LoungeMark').Source=$mark
$window.Icon=$mark
