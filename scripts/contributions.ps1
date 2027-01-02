# Draws public GitHub contributions as an animated 3D SVG: the last 12 weeks,
# starting from the first active day in them.
# Works in Windows PowerShell 5.1 and PowerShell 7.
param([string]$User = '100rab100', [string]$Out = 'assets/contributions.svg', [int]$Weeks = 12)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
$inv = [Globalization.CultureInfo]::InvariantCulture
function Num($n) { ([double]$n).ToString('0.##', $inv) }

$html = (Invoke-WebRequest "https://github.com/users/$User/contributions" -UseBasicParsing -TimeoutSec 30).Content
$counts = @{}
foreach ($m in [regex]::Matches($html, '(?s)<tool-tip[^>]*for="(contribution-day-component-\d+-\d+)"[^>]*>\s*(No|[\d,]+) contribution')) {
  $v = $m.Groups[2].Value; $counts[$m.Groups[1].Value] = if ($v -eq 'No') { 0 } else { [int]($v -replace ',', '') }
}
$days = foreach ($m in [regex]::Matches($html, '<td[^>]*data-date="([\d-]+)"[^>]*>')) {
  $id = [regex]::Match($m.Value, 'id="(contribution-day-component-(\d+)-(\d+))"')
  if (-not $counts.ContainsKey($id.Groups[1].Value)) { throw "No count found for $($m.Groups[1].Value)" }
  [pscustomobject]@{ date = $m.Groups[1].Value; row = [int]$id.Groups[2].Value; week = [int]$id.Groups[3].Value
    level = [int][regex]::Match($m.Value, 'data-level="(\d)"').Groups[1].Value; count = $counts[$id.Groups[1].Value] }
}
$days = @($days | Sort-Object date)
if ($days.Count -lt 300) { throw "Only $($days.Count) days found. GitHub may have changed its page." }

$total = [int](([regex]::Match($html, '(?s)<h2[^>]*>\s*([\d,]+)\s*contributions?').Groups[1].Value) -replace ',', '')
# Days in a row, ending today, or yesterday when today has nothing yet
$i = $days.Count - 1; if ($days[$i].count -eq 0) { $i-- }
$streak = 0; while ($i -ge 0 -and $days[$i].count -gt 0) { $streak++; $i-- }

$last = ($days | Measure-Object week -Maximum).Maximum; $first = $last - $Weeks + 1
$show = @($days | Where-Object { $_.week -ge $first })
# Leave out the empty days before the first active one
$start = @($show | Where-Object { $_.count -gt 0 })[0]
if ($start) { $show = @($show | Where-Object { $_.date -ge $start.date }); $first = $start.week }
$n = $last - $first + 1
function Day($d, $f) { [datetime]::ParseExact($d, 'yyyy-MM-dd', $inv).ToString($f, $inv) }
$max = [Math]::Max(1, ($show | Measure-Object count -Maximum).Maximum)

$a = [Math]::Min(32, 470 / ($n + 7)); $b = $a / 2; $x0 = 322 + $a; $y0 = 337 - 7 * $b; $s = $a - 3; $skew = Num ([Math]::Atan(0.5) * 180 / [Math]::PI)
# No contributions: navy. Any contribution: yellow, lighter on the biggest days.
$top = @('#1d3a5a', '#ffb81c', '#ffb81c', '#ffb81c', '#ffd568'); $lft = @('#152c46', '#c98a0c', '#c98a0c', '#c98a0c', '#dba32a'); $rgt = @('#11253b', '#9c6a06', '#9c6a06', '#9c6a06', '#b38016')
$sb = New-Object Text.StringBuilder; $labels = ''
$recent = @($show | Select-Object -Last 7 | ForEach-Object { $_.date })
foreach ($d in ($show | Sort-Object @{e = { $_.row - $_.week } }, row)) {
  $w = $d.week - $first; $r = $d.row; $l = $d.level
  $h = if ($d.count) { 12 + 52 * [Math]::Sqrt($d.count / $max) } else { 4 }
  $hw = Num $s; $hh = $s / 2; $hs = Num $h
  $delay = 'animation-delay:{0}s,{1}s' -f (Num ($w * .09 + $r * .05)), (Num (3 + $w * .16 + $r * .09))
  $many = if ($d.count -eq 1) { '1 contribution' } else { "$($d.count) contributions" }
  $g = '<g data-d="{2}: {3}" transform="translate({0} {1})">' -f (Num ($x0 + ($w + $r) * $a)), (Num ($y0 + ($r - $w) * $b)), (Day $d.date 'ddd, d MMM yyyy'), $many
  if ($d.count) { $sc = ' class="s" style="' + $delay + '"'; $tc = ' class="t" style="--h:' + $hs + 'px;' + $delay + '"' } else { $sc = ''; $tc = '' }
  $g += '<g transform="translate(-{0} 0) skewY({1})"><rect{2} y="-{3}" width="{0}" height="{3}" fill="{4}"/></g>' -f $hw, $skew, $sc, $hs, $lft[$l]
  $g += '<g transform="translate(0 {0}) skewY(-{1})"><rect{2} y="-{3}" width="{4}" height="{3}" fill="{5}"/></g>' -f (Num $hh), $skew, $sc, $hs, $hw, $rgt[$l]
  $face = 'd="M0-{0}L{1} 0 0 {0}-{1} 0z"' -f (Num $hh), $hw; $flash = ''; $at = [Array]::IndexOf($recent, $d.date)
  if ($at -ge 0) {
    $f = '<g class="f{0}" style="animation-delay:{1}s">' -f $(if ($at -eq $recent.Count - 1) { ' z' }), (2 + 2 * $at)
    $flash = "$f<path$tc $face fill=`"#fff`"/></g>"
    $labels += $f + ('<text class="m b" x="36" y="240">{0}</text><text class="k" x="36" y="261">{1}</text></g>' -f (Day $d.date 'ddd, d MMM yyyy'), $many)
  }
  $g += '<g transform="translate(0 -{0})"><path{1} {2} fill="{3}"/>{4}</g></g>' -f $hs, $tc, $face, $top[$l], $flash
  [void]$sb.AppendLine($g)
}
# The date of the last day in each week, and the weekdays along the other edge
foreach ($g in ($show | Group-Object week)) {
  $d = $g.Group[-1]; $w = $d.week - $first
  [void]$sb.AppendLine(('<text class="d" x="{0}" y="{1}">{2}</text>' -f (Num ($x0 + ($w + $d.row + .5) * $a + 5)), (Num ($y0 + ($d.row - $w + .5) * $b + 11)), (Day $d.date 'd MMM')))
}
foreach ($r in 0..6) {
  [void]$sb.AppendLine(('<text class="d" x="{0}" y="{1}" text-anchor="end">{2}</text>' -f (Num ($x0 + ($r - .5) * $a - 5)), (Num ($y0 + ($r + .5) * $b + 11)), @('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat')[$r]))
}
$range = (Day $show[0].date 'd MMM yyyy') + ' to ' + (Day $show[-1].date 'd MMM yyyy')
$since = if ($streak) { ', since ' + (Day $days[$i + 1].date 'd MMM') } else { '' }
$totalText = $total.ToString('N0', $inv); $dayWord = if ($streak -eq 1) { 'day' } else { 'days' }
$svg = @"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 846 372" role="img" aria-label="$totalText contributions in the last year. Current streak: $streak $dayWord.">
<style>
text{font-family:'Segoe UI',Helvetica,Arial,sans-serif;fill:#a9bdd0}
.n{font-weight:700;font-size:54px;fill:#ffb81c}.m{font-size:18px;fill:#eef4fa}.k{font-size:14px}.d{font-size:13px}.b{font-weight:600}
.s{transform-origin:0 0;animation:up .9s cubic-bezier(.2,.8,.3,1) backwards,wave 7s ease-in-out infinite}
.t{animation:upt .9s cubic-bezier(.2,.8,.3,1) backwards,wavet 7s ease-in-out infinite}
@keyframes up{from{transform:scaleY(0)}}
@keyframes upt{from{transform:translateY(var(--h))}}
@keyframes wave{0%,24%,100%{transform:scaleY(1)}12%{transform:scaleY(1.3)}}
@keyframes wavet{0%,24%,100%{transform:translateY(0)}12%{transform:translateY(calc(var(--h)*-.3))}}
.f{opacity:0;animation:show 14s linear infinite}
@keyframes show{0%,14.2%,100%{opacity:0}1%,13.2%{opacity:1}}
@media(prefers-reduced-motion:reduce){.s,.t,.f{animation:none}.z{opacity:1}}
</style>
<rect width="846" height="372" rx="14" fill="#0c1d30"/>
<text class="n" x="36" y="76">$totalText</text><text class="m" x="36" y="104">contributions in the last year</text>
<text class="n" x="36" y="172">$streak</text><text class="m" x="36" y="200">$dayWord in a row$since</text>
<text class="k" x="36" y="306">$range</text><text class="k" x="36" y="326">One block a day. Taller means</text><text class="k" x="36" y="346">more contributions.</text>
$($sb.ToString())$labels</svg>
"@
$path = if ([IO.Path]::IsPathRooted($Out)) { $Out } else { Join-Path (Get-Location).Path $Out }
[IO.File]::WriteAllText($path, $svg.Replace("`r`n", "`n"), (New-Object Text.UTF8Encoding $false))
"$totalText contributions, $streak in a row, $($show.Count) blocks, tallest day $max"
