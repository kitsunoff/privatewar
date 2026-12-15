# Supplemental, opt-in, sampled observations. The base query validates all rows first.
def anomaly_report($configs; $report):
  {jump_min_samples:3, behavior_min_changes:3, contact_min_samples:3, empty_min_samples:3,
   max_cache_age_seconds:1, min_pair_gap_seconds:0.5, max_pair_gap_seconds:1.5,
   idle_min_pairs:3, idle_max_displacement:1, min_move_intent:1, repath_min_delta:3} as $defaults |
  if ($configs | length) != 1 or ($configs[0] | type) != "object" then error("config must be one object") else . end |
  ($defaults + $configs[0]) as $cfg |
  if (($configs[0] | keys) - ($defaults | keys) | length) != 0 or
    any($cfg | to_entries[]; (.value | type) != "number" or (.value | isnan) or (.value | isinfinite) or .value <= 0) or
    any(["jump_min_samples", "behavior_min_changes", "contact_min_samples", "empty_min_samples", "idle_min_pairs", "repath_min_delta"][];
      $cfg[.] != ($cfg[.] | floor)) or $cfg.min_pair_gap_seconds > $cfg.max_pair_gap_seconds
  then error("invalid anomaly config") else . end |
  . as $input |
  $report as $base |
  def active: .kind == "sample" and .phase == "LIVE" and .bot == true and .alive == true and .observer == 0 and
    (.entity | type) == "number";
  def fresh($name): (.[$name] | type) == "number" and .[$name] >= 0 and .[$name] <= $cfg.max_cache_age_seconds;
  def same_life($a; $b; $events):
    ($b.time - $a.time) as $gap |
    $a.entity == $b.entity and $gap >= $cfg.min_pair_gap_seconds and $gap <= $cfg.max_pair_gap_seconds and
    ([ $events[] | select((.kind == "death" or .kind == "PlayerSpawn" or .kind == "PW_PlayerSpawned") and
      .time >= $a.time and .time <= $b.time) ] | length) == 0;
  def numeric_present($key): (.[$key] | type) == "number" and (.[$key] | isnan | not) and (.[$key] | isinfinite | not);
  def integer_present($key): numeric_present($key) and .[$key] == (.[$key] | floor);
  def goal_known: active and integer_present("goalInstance") and .goalInstance > 0 and
    integer_present("repaths") and .repaths >= 0;
  def result($known; $hits; $minimum; $label):
    if $known == 0 then {status:"NOT_MEASURED", reason:"required active samples or fields unavailable", confidence:"none", known:0, hits:null}
    elif $hits < $minimum then {status:"BELOW_THRESHOLD", reason:"sampled window below threshold; absence not established", confidence:"low", known:$known, hits:$hits}
    else {status:"OBSERVED", reason:$label, confidence:"low", known:$known, hits:$hits} end;
  def position:
    if (.pos | type) != "string" then null else
      ([.pos | splits("\\s+") | select(length > 0) | try tonumber catch null]) as $p |
      if ($p | length) == 3 and all($p[]; type == "number" and (isnan | not) and (isinfinite | not)) then $p else null end end;
  def has_path: (.path | type) == "array" and (.path | length) >= 3 and (.path | length) % 3 == 0 and
    all(.path[]; type == "number" and (isnan | not) and (isinfinite | not));
  def move_known: active and numeric_present("intentMove") and .intentMove >= 0 and has_path and (position != null);
  def streak($samples; $events; test):
    reduce ($samples[] | {row:., value:test}) as $entry ({last:null, count:0, max:0, known:0};
      $entry.row as $s | $entry.value as $value |
      if ($value | type) == "boolean" then
        .known += 1 |
        if $value then
          .count = (if .last != null and same_life(.last; $s; $events) then .count + 1 else 1 end) |
          .max = ([.max, .count] | max) | .last = $s
        else .count = 0 | .last = null end
      else .count = 0 | .last = null end);
  [ .[] | select(._runtime_failed != true and (.player | type) == "number") ] |
  group_by([.match, .round, .phase, .player]) |
  map(. as $rows | .[0] as $key | [$rows[] | select(.kind == "sample") | .] | sort_by(.time, .tick) as $samples |
    [$input[] | select(.player == $key.player)] as $playerRows |
    [$playerRows[] | select(.kind == "sample")] as $playerSamples |
    ($samples | streak(.; $rows; if active and (.intentJump | type) == "boolean" then .intentJump else null end)) as $jump |
    [range(1; $samples | length) as $i | $samples[$i-1] as $a | $samples[$i] as $b |
      {a:$a, b:$b, same:(same_life($a; $b; $playerRows) and
        ([$playerSamples[] | select(.time >= $a.time and .time <= $b.time)] | length) == 2 and
        ([$input[] | select((.kind == "phase" or .kind == "round_preparing") and .time >= $a.time and .time <= $b.time)] | length) == 0)}] as $pairs |
    (reduce $pairs[] as $p ({known:0, run:0, max:0};
      if $p.same and ($p.a | move_known) and ($p.b | move_known) then
        .known += 1 | (($p.a | position) as $a | ($p.b | position) as $b |
          [range(0; 3) as $j | ($a[$j] - $b[$j]) * ($a[$j] - $b[$j])] | add | sqrt) as $d |
        if $p.a.intentMove > 0 and $p.b.intentMove > 0 and
          $p.a.intentMove >= $cfg.min_move_intent and $p.b.intentMove >= $cfg.min_move_intent and
          $d <= $cfg.idle_max_displacement then .run += 1 | .max = ([.run, .max] | max) else .run = 0 end
      else .run = 0 end)) as $idle |
    [range(1; $samples | length) as $i | $samples[$i-1] as $a | $samples[$i] as $b |
      if ($a | active) and ($b | active) and same_life($a; $b; $rows) and
        ($a.behavior | type) == "string" and $a.behavior != "" and
        ($b.behavior | type) == "string" and $b.behavior != "" then
        {changed:($a.behavior != $b.behavior)} else {changed:false, invalid:true} end] as $behaviors |
    (reduce $behaviors[] as $p ({run:0, max:0, known:0, total:0};
      if $p.invalid then .run = 0 else .known += 1 |
        if $p.changed then .run += 1 | .total += 1 | .max = ([.max, .run] | max) else .run = 0 end end)) as $changes |
    ($samples | streak(.; $rows; if active and (.target | type) == "string" and .target != "" and
      (.contactSource | type) == "string" and .contactSource != "" and
      (.targetVisible | type) == "boolean" and fresh("contactAge") and
      (.attackHeld | type) == "boolean" and integer_present("bulletHookCalls") and .bulletHookCalls >= 0 and
      (.cachedReloading | type) == "boolean" and fresh("tacticsAge") then
      .targetVisible == true and .attackHeld == false and .bulletHookCalls == 0 and .cachedReloading == false else null end)) as $quiet |
    ($samples | streak(.; $rows; if active and (.weapon | type) == "string" and .weapon != "" and
      integer_present("clip") and .clip >= 0 and integer_present("cachedCapacity") and .cachedCapacity > 0 and
      .clip <= .cachedCapacity and integer_present("cachedReserve") and .cachedReserve >= 0 and fresh("tacticsAge") then
      .clip == 0 and .cachedReserve == 0 else null end)) as $empty |
    (reduce $pairs[] as $p ({next:0, current:null, segments:[], resets:0, quarantined:0};
      if $p.same and ($p.a | goal_known) and ($p.b | goal_known) and
        $p.a.goalInstance == $p.b.goalInstance then
        if .current == null then
          .next += 1 | .segments += [{segment:.next, entity:$p.a.entity, goal_instance:$p.a.goalInstance, delta:0, pairs:0, invalid:false}] |
          .current = (.segments | length) - 1
        else . end |
        if $p.b.repaths < $p.a.repaths then
          if .segments[.current].invalid == false then .quarantined += 1 end |
          .resets += 1 | .segments[.current].invalid = true
        elif .segments[.current].invalid == false then
          .segments[.current].delta += ($p.b.repaths - $p.a.repaths) | .segments[.current].pairs += 1
        else . end
      else .current = null end)) as $goalSegments |
    [$goalSegments.segments[] | select(.invalid == false and .pairs > 0) |
      {segment, entity, goal_instance, observed_delta:.delta, known_pairs:.pairs}] as $goals |
    ([$goals[].known_pairs] | add // 0) as $goalPairs |
    ([$goals[].observed_delta] | max // 0) as $maxDelta |
    {match:$key.match, round:$key.round, phase:$key.phase, player:$key.player,
      active_samples:([$samples[] | select(active)] | length),
      samples:($samples | length),
      ineligible_behavior_pairs:([$behaviors[] | select(.invalid == true)] | length),
      jump:(result($jump.known; $jump.max; $cfg.jump_min_samples; "consecutive sampled jump intent, not attempts") +
        {max_consecutive:(if $jump.known == 0 then null else $jump.max end)}),
      behavior:(result($changes.known; $changes.max; $cfg.behavior_min_changes;
        "consecutive adjacent sampled behavior changes, not all transitions") +
        {changes:(if $changes.known == 0 then null else $changes.total end),
          max_consecutive:(if $changes.known == 0 then null else $changes.max end)}),
      visible_inactive:result($quiet.known; $quiet.max; $cfg.contact_min_samples;
        "consecutive sampled cached-visible, no attack, previous-interval bullet hook or cached reload; not current LOS"),
      empty:result($empty.known; $empty.max; $cfg.empty_min_samples;
        "consecutive sampled empty clip and fresh cached zero reserve, not a reload failure"),
      idle:(result($idle.known; $idle.max; $cfg.idle_min_pairs; "adjacent low-displacement samples with nonzero movement intent and sampled paths") +
        {max_consecutive:(if $idle.known == 0 then null else $idle.max end)}),
      repaths:(result($goalPairs; $maxDelta; $cfg.repath_min_delta; "observed per-goal request-counter delta, not completed paths") +
        {goals:$goals, counter_resets:$goalSegments.resets, quarantined_segments:$goalSegments.quarantined})}) as $groups |
  $base + {anomalies:{config:$cfg, groups:$groups,
    sampler_coverage:{frames_with_bot_limit:([$input[] | select(.kind == "frame" and integer_present("botsSkipped") and .botsSkipped > 0)] | length),
      frames_with_known_limit:([$input[] | select(.kind == "frame" and integer_present("botsSkipped") and .botsSkipped >= 0)] | length)},
    spawn_proximity:($base.spawn_proximity + {status:(if $base.spawn_proximity.comparable_pairs == 0 then "NOT_MEASURED"
      elif $base.spawn_proximity.near_pairs > 0 then "OBSERVED" else "BELOW_THRESHOLD" end),
      confidence:(if $base.spawn_proximity.comparable_pairs > 0 then "low" else "none" end),
      reason:"Existing 32-unit, 0.25-second sampled pair association; not overlap or collision"}),
    start_limits:{status:"NOT_MEASURED", confidence:"none", reason:"required per-map capacity and intended roster are not exposed"},
    limits:"Illustrative thresholds; sampled associations only, no causal or uninterrupted-state inference.",
    coverage_warning:(if $base.status != "complete" then "Incomplete or dropped capture: do not infer absence." else null end)}}
