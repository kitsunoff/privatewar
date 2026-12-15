# Offline analysis of one runtime-sample v1 run. Unknown is null, with explicit known denominators.
def require($p; $message): if $p then . else error($message) end;
def ident: [.match, .round, .phase, .player];
def pos:
  if (.pos | type) != "string" then null else
    (.pos | [splits("\\s+") | select(length > 0)]) as $parts |
    if ($parts | length) != 3 then null else
      ([$parts[] | try tonumber catch null]) as $p |
      if all($p[]; type == "number" and isinfinite == false and isnan == false) then $p else null end
    end
  end;
def numeric($key): [ .[] | .[$key] | select(type == "number") ];
def bools($key): [ .[] | .[$key] | select(type == "boolean") ];
def counttrue: if length == 0 then null else map(select(. == true)) | length end;
def countpositive: if length == 0 then null else map(select(. > 0)) | length end;
def scheduler_values($key):
  [.[] | .scheduler | objects | .[$key] | numbers | select(. >= 0 and (isinfinite or isnan | not))];
def endpoints($key):
  scheduler_values($key) | map(select(. == floor)) | {known:length, first:.[0], last:.[-1]};
def schedulerreport:
  [.[] | select(.frame | numbers | . >= 1 and . <= 30 and . == floor)] |
  group_by(.frame) | map(select(length == 1) | .[0]) |
  group_by([.match, .round, .phase]) |
  map(sort_by(.frame) | .[0] as $key |
    (scheduler_values("lastTickMs") | sort) as $times |
    (scheduler_values("deferred") | map(select(. == floor))) as $defers |
    ($times | length) as $n |
    {match:$key.match, round:$key.round, phase:$key.phase, frames:length,
      last_tick_ms:{known:$n, median:(if $n == 0 then null else
        ($times[(($n - 1) / 2 | floor)] + $times[($n / 2 | floor)]) / 2 end), max:($times | max)},
      deferred:{known:($defers | length), positive:($defers | countpositive)},
      over_budget_ticks:endpoints("overBudgetTicks"), errors:endpoints("errors")});
def dist($a; $b): [range(0; 3) as $j | ($a[$j] - $b[$j]) * ($a[$j] - $b[$j])] | add | sqrt;
def distances($samples; $events):
  [$samples | sort_by(.time, .tick) | . as $s | range(1; length) as $i |
    [$s[$i-1], $s[$i]] | .[0] as $a | .[1] as $b |
    select($a.phase == "LIVE" and $a.bot == true and $b.bot == true and
      $a.alive == true and $b.alive == true and $a.observer == 0 and $b.observer == 0 and
      $a.entity != null and $a.entity == $b.entity) |
    ($b.time - $a.time) as $dt |
    if $dt < 0.5 or $dt > 1.5 then {gap:true}
    elif any($events[]; (.kind == "death" or .kind == "PlayerSpawn" or .kind == "PW_PlayerSpawned") and
      (.time | type) == "number" and .time > $a.time and .time <= $b.time) then {boundary:true}
    else
      ($a | pos) as $pa | ($b | pos) as $pb |
      if $pa == null or $pb == null then {unknown:true} else
        {distance: dist($pa; $pb)}
      end
    end];
def groupreport($spawnPairs; $near):
  . as $rows | .[0] as $key | [$rows[] | select(.kind == "sample")] as $samples |
  [$samples[] | select(.phase == "LIVE" and .bot == true and .alive == true and .observer == 0)] as $active |
  ($active | bools("attackHeld")) as $attacks | ($active | numeric("bulletHookCalls")) as $hooks |
  [$active[] | select((.target | type) == "string")] as $targets |
  [$targets[] | select(.target != "")] as $present |
  [$targets[] | select(.target == "")] as $absent |
  ($samples | distances(.; $rows)) as $pairs |
  [$pairs[] | select(has("distance"))] as $valid |
  [$spawnPairs[] | select((.a.player == $key.player or .b.player == $key.player) and
    .a.match == $key.match and .a.round == $key.round and .a.phase == $key.phase)] as $ownPairs |
  [$near[] | select((.a.player == $key.player or .b.player == $key.player) and
    .a.match == $key.match and .a.round == $key.round and .a.phase == $key.phase)] as $ownNear |
  {
    match:$key.match, round:$key.round, phase:$key.phase, player:$key.player,
    entities:([$samples[].entity | select(. != null)] | unique),
    samples:($samples | length), active_samples:($active | length), events:{deaths:([$rows[] | select(.kind == "death")] | length),
      spawns:([$rows[] | select(.kind == "PlayerSpawn" or .kind == "PW_PlayerSpawned")] | length)},
    movement:{valid_pairs:($valid | length), stationary_pairs:(if ($valid | length) == 0 then null else [$valid[] | select(.distance == 0)] | length end),
      discontinuous_pairs:([$pairs[] | select(.gap == true)] | length),
      boundary_pairs:([$pairs[] | select(.boundary == true)] | length), unknown_pairs:([$pairs[] | select(.unknown == true)] | length)},
    spawn_proximity:{comparable_pairs:($ownPairs | length),
      near_pairs:(if ($ownPairs | length) == 0 then null else ($ownNear | length) end),
      death_within_5s:(if ($ownPairs | length) == 0 then null else
        [$rows[] | select(.kind == "death") | . as $death | select(any($ownNear[];
          $death.time >= .time and $death.time <= (.time + 5)))] | length end)},
    combat:{attack_known:($attacks | length), attack_held:($attacks | counttrue), bullet_hook_known:($hooks | length),
      bullet_hook_positive:($hooks | countpositive),
      hook_attack_known:([$active[] | select((.bulletHookCalls | type) == "number" and (.attackHeld | type) == "boolean")] | length),
      bullet_hook_without_attack:([$active[] | select((.bulletHookCalls | type) == "number" and .bulletHookCalls > 0 and .attackHeld == false)] | length),
      target_known:($targets | length), target_present:($present | length), target_absent:($absent | length),
      target_present_attack_known:([$present[] | select((.attackHeld | type) == "boolean")] | length),
      target_present_attack_held:([$present[] | select(.attackHeld == true)] | length),
      target_absent_attack_known:([$absent[] | select((.attackHeld | type) == "boolean")] | length),
      target_absent_attack_held:([$absent[] | select(.attackHeld == true)] | length)},
    timeline:(if $timeline then [$rows[] | {time,tick,kind,alive,observer,pos,attackHeld,bulletHookCalls,target,behavior,reason} | with_entries(select(.value != null))] else null end)
  } | if $timeline then . else del(.timeline) end;
([.[] | select(._runtime_failed == true)] | length) as $failures |
map(select(._runtime_failed != true)) |
map(require(type == "object" and .schema == 1 and (.kind | type) == "string" and (.run | type) == "string" and
  (.time | type) == "number" and (.tick | type) == "number" and (.phase | type) == "string" and
  (.match | type) == "number" and (.round | type) == "number";
  "unsupported or malformed runtime row")) |
require(length > 0; "no runtime rows") |
require(([.[].run] | unique | length) == 1; "multiple runs require separate analysis") |
. as $rows |
[$rows[] | select(.kind == "begin")] as $begin |
[$rows[] | select(.kind == "end")] as $end |
require(($begin | length) <= 1 and ($end | length) <= 1; "duplicate begin/end") |
require(($begin | length) == 0 or ($end | length) == 0 or
  (($begin[0].time | type) == "number" and ($end[0].time | type) == "number" and $begin[0].time <= $end[0].time);
  "invalid boundary times") |
([$rows[] | select(.kind == "sample")] | length) as $count |
[$rows[] | select(.kind == "frame")] as $frames |
[$frames[].frame] as $ordinals |
($ordinals | length) as $frameCount |
([$ordinals[] | select(type == "number" and . >= 1 and . <= 30 and . == floor)] | unique) as $validOrdinals |
[$rows[] | select(.kind == "PW_PlayerSpawned" and (.player | type) == "number" and
  (.time | type) == "number" and (pos != null))] as $spawns |
[$spawns | range(0; length) as $i | range($i + 1; length) as $j | .[$i] as $a | .[$j] as $b |
  select($a.player != $b.player and $a.match == $b.match and $a.round == $b.round and $a.phase == $b.phase and
    (($a.time - $b.time) | fabs) <= 0.25) |
  {a:$a, b:$b, time:([$a.time, $b.time] | max), distance:dist(($a | pos); ($b | pos))}] as $spawnPairs |
[$spawnPairs[] | select(.distance < 32)] as $near |
{
  schema:1, run:$rows[0].run,
  status:(if $failures > 0 or ($begin | length) != 1 or ($end | length) != 1 then "incomplete"
    elif ($end[0].dropped | type) != "number" or ($end[0].frames | type) != "number" then "incomplete"
    elif $end[0].frames != 30 or $end[0].dropped < 0 or $end[0].dropped != ($end[0].dropped | floor)
      or $frameCount != ($validOrdinals | length) or (30 - $frameCount) > $end[0].dropped then "incomplete"
    elif $end[0].dropped > 0 then "complete_with_drops" else "complete" end),
  coverage:{rows:($rows | length), sample_rows:$count, observed_frame_rows:$frameCount,
    missing_frame_rows:(30 - ($validOrdinals | length)), observer_failed:($failures > 0),
    begin:($begin | length), end:($end | length),
    frames:($end[0].frames // null), dropped:($end[0].dropped // null)},
  spawn_proximity:{comparable_pairs:($spawnPairs | length), near_pairs:(if ($spawnPairs | length) == 0 then null else ($near | length) end)},
  scheduler:($frames | schedulerreport),
  methodology:{sample_interval_seconds:1, max_pair_gap_seconds:1.5, stationary:"exact equal sampled positions",
    spawn_proximity:"PW_PlayerSpawned pairs within 0.25 seconds and 32 units, not a hull or collision check; deaths within five seconds are temporal associations only",
    bullet_hook:"EntityFireBullets calls in previous sample interval, not hit or confirmed damage",
    target:"bot debug target field, not proof of current visibility",
    active:"LIVE bot samples with alive=true and observer=0; unknown state is excluded",
    limits:"sampled observations only; missing rows, between-sample movement and causes are unknown"},
  groups:([$rows[] | select((.player | type) == "number" and (.match | type) == "number" and
      (.round | type) == "number" and (.phase | type) == "string")] |
    group_by(ident) | map(groupreport($spawnPairs; $near)))
}
