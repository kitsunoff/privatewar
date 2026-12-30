# Derived geometry uses positions/velocities only; no map traces, distance interpolation, or wall inference.
def delta($a; $b): [range(3) as $x | $a[$x] - $b[$x]];
def xy_norm: (.[0]*.[0] + .[1]*.[1]) | sqrt;
def norm: (.[0]*.[0] + .[1]*.[1] + .[2]*.[2]) | sqrt;
def range_xy($a; $b): if ($a|vec) and ($b|vec) then delta($a;$b)|xy_norm else null end;
def range_3d($a; $b): if ($a|vec) and ($b|vec) then delta($a;$b)|norm else null end;
def course:
    if vec and xy_norm > 0 then atan2(.[1]; .[0]) * (180 / 3.141592653589793) else null end;
def bearing($origin; $point): if ($origin|vec) and ($point|vec) then delta($point;$origin)|course else null end;
def wrap_distance($a; $b):
    if ($a|num) and ($b|num) then ($a - $b) as $d | ($d - 360 * ((($d + 180) / 360)|floor))|fabs else null end;
def horizontal_speed: .v | if vec then xy_norm else null end;
def moving: horizontal_speed as $speed | if $speed == null then null else $speed >= 25 end;
def radial_band($distance; $radius):
    if $distance <= 0.25*$radius then "inner_25pct"
    elif $distance <= 0.50*$radius then "25_to_50pct"
    elif $distance <= 0.75*$radius then "50_to_75pct" else "outer_25pct" end;
def angular_sector($from; $to):
    bearing($from;$to) | if num then ((. + 360) / 45 | floor) % 8 else null end;
def inside($frame):
    if .life_status == "dead" or .life_status == "observing" then false
    elif .life_status == "active" and (.p|vec) then
        range_xy(.p;$frame.center) <= $frame.radius and
        (.p[2] - $frame.center[2]) <= $frame.above and (.p[2] - $frame.center[2]) >= -$frame.below
    else null end;
def location($inside):
    if .life_status != "active" or $inside == null then "unknown"
    elif $inside then "on_site" elif .moving == true then "off_site_moving" else "off_site" end;
def lateral_eye:
    if (.eye|angles) and (.v|vec) then
        (.eye[1] * (3.141592653589793 / 180)) as $rad | (.v[1] * ($rad|cos) - .v[0] * ($rad|sin)) | fabs
    else null end;
def lateral_waypoint:
    bearing(.p; .waypoint) as $yaw
    | if ($yaw|num) and (.v|vec) then .eye = [0,$yaw] | lateral_eye else null end;
def angles_from_yaw:
    . as $s | (if .eye|angles then .eye[1] else null end) as $yaw
    | {eye_velocity_deg:wrap_distance($yaw;($s.v|course)),
       eye_waypoint_deg:wrap_distance($yaw;bearing(.p;.waypoint)),
       eye_contact_deg:wrap_distance($yaw;bearing(.p;(contact_obj|.p)))};

# Runs are consecutive observed bins with the same keys, not elapsed dwell or continued behaviour.
def adjacent_runs(key):
    group_by(key) | map(sort_by(.i))
    | [ .[] | reduce .[] as $row ([];
        if length > 0 and .[-1][-1].i + 1 == $row.i then .[-1] += [$row] else . + [[$row]] end)[] ];
def clock_tuple: {i,t,tick};
def span:
    {first_i:.[0].i, last_i:.[-1].i, samples:length, first_t:.[0].t, last_t:.[-1].t,
     first_tick:.[0].tick, last_tick:.[-1].tick};
def dwell:
    adjacent_runs([.bot,.life]) | map(span) | {runs:length, longest_samples:([.[].samples]|max // 0)};

def pair_displacement($a; $b):
    [($a.v[0] + $b.v[0]), ($a.v[1] + $b.v[1])] as $sum | ($sum|xy_norm) as $speed
    | if $speed > 0 then
        delta($b.p;$a.p) as $d | {along:((($d[0]*$sum[0] + $d[1]*$sum[1])/$speed)|fabs),
                                  across:((($d[0]*$sum[1] - $d[1]*$sum[0])/$speed)|fabs)}
      else {along:null, across:null} end;
def pair_row($a; $b):
    ($b|clock_tuple) + {bots:[$a.bot,$b.bot], life:[$a.life,$b.life],
       both_active:($a.life_status == "active" and $b.life_status == "active"),
       height_gap:(if ($a.p|vec) and ($b.p|vec) then ($a.p[2] - $b.p[2])|fabs else null end),
       distance:range_xy($a.p;$b.p),
       both_moving:($a.moving == true and $b.moving == true),
       location:(if $a.location == $b.location then $a.location else "mixed_or_unknown" end)}
    | if .both_active and .both_moving and (.distance|num) and .height_gap <= 32 then
        . + {heading:wrap_distance(($a.v|course);($b.v|course)),
             speed_gap:((($a|horizontal_speed) - ($b|horizontal_speed))|fabs)} + pair_displacement($a;$b)
      else . + {heading:null, along:null, across:null, speed_gap:null} end;
def pair_list:
    sort_by(.bot) | range(length) as $a | range($a+1;length) as $b | [.[$a],.[$b]];
def pair_threshold($distance; $heading):
    map(select(.heading|num)) as $known | [$known[]|select(.distance < $distance and .heading <= $heading)] as $aligned
    | {distance:$distance, heading_deg:$heading, known:($known|length), aligned:($aligned|length),
       aligned_speed_gap:([$aligned[].speed_gap]|stats),
       following:([$aligned[]|select(.along != null and .along > .across)]|length),
       side_by_side:([$aligned[]|select(.along != null and .along <= .across)]|length),
       episodes:($aligned|adjacent_runs([.bots,.life])| map(select(length >= 3) |
         {bots:.[0].bots, life:.[0].life, location_samples:(group_by(.location)|map({key:.[0].location,value:length})|from_entries),
          mean_along:([.[].along]|stats|.mean), mean_across:([.[].across]|stats|.mean)} + span))};
def proximity:
    [ .[] | .bots | pair_list | pair_row(.[0];.[1]) ] as $pairs
    | [$pairs[]|select(.both_active)] as $active_pairs
    | ([$active_pairs[]|select((.distance|num) and .height_gap <= 32)] | group_by(.i) |
      map({key:(.[0].i|tostring),value:.}) | from_entries) as $nearby
    | {active_pairs:($active_pairs|length), position_unknown:([$active_pairs[]|select(.distance == null)]|length),
       height_excluded:([$active_pairs[]|select(.height_gap != null and .height_gap > 32)]|length),
       planar_distance:([$active_pairs[]|if .height_gap != null and .height_gap <= 32 then .distance else null end]|stats),
       nearest_ally_distance:([.[] | ($nearby[.i|tostring] // []) as $local | .bots[] | select(.life_status == "active") | .bot as $bot |
           ([$local[]|select(.bots|index($bot) != null)|.distance]|min)]|stats),
       thresholds:[$pairs|pair_threshold(72;15), pair_threshold(96;20), pair_threshold(120;30)]};
