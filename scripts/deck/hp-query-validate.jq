# Only bare JSONL from the ordered export is accepted. Keep bytes/line numbers, not raw text or parser errors.
def hp_lines:
    split("\n") | if .[-1] == "" then .[:-1] else . end | to_entries
    | map(.key as $line | .value as $text | {line:($line+1), bytes:(($text|utf8bytelength)+1),
           row:(try ($text|fromjson|if type == "object" then . else null end) catch null)});
def envelope:
    .row | obj | .schema == 2 and (.run | str) and
    (.kind | one_of(["begin", "frame", "sample", "end"]));
def by_bin:
    group_by(.row.i) | map({key:(.[0].row.i|tostring), value:.}) | from_entries;
def bins(f): map(select(f)|.i) | unique;
def roster_valid:
    type == "array" and length == 10 and
    all(.[]; obj|(.id|posint) and (.entity|posint) and (.team|team) and .difficulty == "veteran") and
    ([.[].id]|unique|length) == 10 and ([.[].entity]|unique|length) == 10 and
    ([.[]|select(.team == 1)]|length) == 5;
def roster_map:
    .roster | arr | map(obj|select(.id|posint)) | sort_by(.team,.id) | unique_by(.id) | sort_by(.team,.id)
    | to_entries | map({key:(.value.id|tostring), value:(.value + {bot:bot_label(.key)})}) | from_entries;
def header_context:
    .map == "de_port" and .mode == "hardpoint" and (.generation|posint) and (.playAt|nn) and
    .expectedBins == 300 and .expectedBots == 10 and
    (.settings|obj|.timelimit == 300 and .scorelimit == 1000 and .zonetime == 60 and
       .fill == 10 and .difficulty == "veteran") and
    (.build | if type == "string" then test("^[0-9a-f]{7,40}$") else false end);
def observer_valid($roster):
    .observer | obj | (.id|posint) and ($roster[(.id|tostring)] == null) and
    .team == 1002 and .mode == 6 and (.alive|bo) and (.solid|uint) and .move == 10 and
    .spectating == true and (.noDraw|bo) and .npcNoTarget == true and .notSolid == true;
def frame_clock:
    (.t|num) and .t >= .i and .t < .i+1 and (.tick|uint) and (.wall|nn) and
    (.late|nn) and within(.late; (.t-.i); 0.000001);
def scoreboard_valid:
    (.score | type == "array" and length == 2 and all(.[]; uint and . < 1000)) and
    (.control|one_of([0,1,2])) and (.contested|bo) and (.contested == false or .control == 0);
def zone_valid($begin):
    if (.i|bin|not) then false else (.i/60|floor) as $earliest | (.visit|posint) and .visit <= 5 and
    (.visit == $earliest + 1 or (.i % 60 == 0 and .visit == $earliest and .late <= 0.25)) and
    .zone == (zone_names[.visit-1]) and (.center|vec) and .radius == 160 and .above == 96 and .below == 16 and
    (if ($begin.playAt|nn) then within(.zoneDeadline; ($begin.playAt + 60*.visit); 0.000001) else false end) end;
def result_valid:
    obj | (.standings | arr | map(obj) | sort_by(.id)) as $standings |
    .reason == "Hardpoint" and .teams == true and (.draw|bo) and
    ($standings|length) == 2 and [$standings[].id] == [1,2] and all($standings[]; .score|uint and . < 1000) and
    ($standings[0].score == $standings[1].score) == .draw and
    (if .draw then .winner == null else .winner == ($standings|max_by(.score)|.id) end);
def finish_valid($begin; $last):
    .status == "ok" and .cleanup == true and (.t|num) and .t >= 300 and (.tick|uint) and
    (.tick >= ($last.tick // 0)) and (if ($begin.playAt|nn) then within(.deadline; ($begin.playAt + 300); 0.000001) else false end) and
    (.result|result_valid) and ((.result.standings|sort_by(.id)|[.[].score]) as $scores |
        (($last.score|tuple(2)|not) or ($scores[0] >= $last.score[0] and $scores[1] >= $last.score[1])));
def declarations_valid($f; $s):
    (.frames|uint) and .frames == $f and $f == 300 and (.samples|uint) and .samples == $s and $s == 3000 and
    .omitted == 0 and ((has("dropped")|not) or .dropped == 0) and ((has("skipped")|not) or .skipped == 0);

# Track observed output order before grouping. Per-bin joins must not silently sort a broken stream.
def stream_order($run_rows):
    reduce $run_rows[] as $line ({current:null, previous:null, bad_frames:[], bad_samples:[], bad_clocks:[]};
        $line.row as $r | if $r.kind == "frame" and ($r.i|bin) then
            if .current != null and $r.i < .current then .bad_frames += [$r.i] else . end
            | .current = $r.i
            | if ($r|frame_clock) then
                if .previous != null and ($r.t <= .previous.t or $r.tick <= .previous.tick or $r.wall < .previous.wall) then
                    .bad_clocks += [$r.i] else . end | .previous = $r
              else . end
        elif $r.kind == "sample" and ($r.i|bin) and $r.i != .current then .bad_samples += [$r.i]
        else . end);
def sample_set($frame; $list; $roster):
    ($list|group_by(.id)) as $by_id
    | {roster:(($by_id|length) == 10 and all($by_id[]; length == 1 and $roster[(.[0].id|tostring)] != null)),
       identity:all($list[]; . as $s | $roster[(.id|tostring)] as $bot |
           (.id|posint) and .entity == $bot.entity and .team == $bot.team and (.life|uint) and (.alive|bo)),
       duplicates:[$by_id[] | select(length > 1) | {bot:$roster[(.[0].id|tostring)].bot, rows:length}],
       clock:all($list[]; (.t|num) and (.tick|uint) and .t == $frame.t and .tick == $frame.tick)};
def bin_details($fs; $ss; $begin; $roster):
    [ range(300) as $i | ($fs[$i|tostring] // []) as $frames | ($frames[0].row|obj) as $f |
      [$ss[$i|tostring][]?.row] as $s
    | {$i, frame:$f, samples:$s, frame_count:($frames|length), checks:{
         clock:($f|frame_clock), phase:($f|.phase == "LIVE" and .generation == $begin.generation and
            (.revision|uint) and ((has("map")|not) or .map == "de_port") and ((has("mode")|not) or .mode == "hardpoint")),
         observer:($f|observer_valid($roster)), zone:($f|zone_valid($begin)), score:($f|scoreboard_valid),
         deadline:($f|(.deadline|num) and ($begin.playAt|nn) and within(.deadline; ($begin.playAt+300); 0.000001)),
         bot_count:($f.bots == 10)}, sample_checks:sample_set($f;$s;$roster)} ];
# Compare only roster-matched observations, independent of field coverage; never invent a missing life.
def bad_life_bins($details):
    [$details[] | select(.frame_count == 1 and .sample_checks.roster and .sample_checks.identity and .sample_checks.clock)
     | .samples[]]
    | group_by(.id) | [ .[] | sort_by(.i) | range(1;length) as $n | .[$n-1] as $p | .[$n] |
        select(.life < $p.life or (.i == $p.i + 1 and $p.alive == false and .alive and .life == $p.life)) | .i ] | unique;
def context_change_bins($details):
    [$details[] | select(.frame_count == 1 and .checks.zone and .checks.phase and .checks.score) | .frame] as $series
    | [ range(1;$series|length) as $i | $series[$i-1] as $p | $series[$i] |
        select(.visit < $p.visit or .revision < $p.revision or .score[0] < $p.score[0] or .score[1] < $p.score[1]) | .i ] as $reversals
    | ([$series | group_by(.zone)[] | select([.[].center]|unique|length != 1) | .[].i] + $reversals) | unique;
def observer_replaced_bins($details):
    [$details[] | select(.frame_count == 1 and .checks.observer) | .frame] | .[0].observer.id as $id
    | [ .[] | select(.observer.id != $id) | .i ];

def anchored_bins($details; $order):
    {missing_bins:($details|bins(.frame_count == 0)), duplicate_frame_bins:($details|bins(.frame_count > 1)),
     bad_clock_bins:($details|bins(.frame_count == 1 and (.checks.clock|not))),
     bad_mode_or_phase_bins:($details|bins(.frame_count == 1 and (.checks.phase|not))),
     bad_observer_bins:(($details|bins(.frame_count == 1 and (.checks.observer|not))) + observer_replaced_bins($details) | unique),
     bad_zone_bins:($details|bins(.frame_count == 1 and (.checks.zone|not))),
     bad_score_or_deadline_bins:($details|bins(.frame_count == 1 and ((.checks.score and .checks.deadline)|not))),
     bad_context_change_bins:context_change_bins($details),
     incomplete_roster_bins:($details|bins((.sample_checks.roster and (.frame_count == 0 or .checks.bot_count))|not)),
     bad_identity_bins:($details|bins(.sample_checks.identity|not)),
     bad_life_bins:bad_life_bins($details),
     sample_clock_bins:($details|bins(.frame_count == 1 and (.sample_checks.clock|not))),
     duplicate_samples:[$details[] | .i as $i | .sample_checks.duplicates[] | {i:$i} + .],
     frame_order_bins:($order.bad_frames|unique), sample_order_bins:($order.bad_samples|unique),
     nonmonotonic_clock_bins:($order.bad_clocks|unique)};
def jitter($details):
    [$details[] | select(.frame_count == 1 and .checks.clock) | .frame] as $frames
    | ([$frames[].late] | stats | del(.total,.unknown)) + {
        wall_minus_simulation:([$frames[]|.wall-.t]|stats),
        adjacent_sample_gap:([range(1;$frames|length) as $n | $frames[$n-1] as $p | $frames[$n] |
            if .i == $p.i + 1 and .t > $p.t then .t - $p.t else null end]|stats)};
def public_result:
    if result_valid then {winner, draw, score:(.standings|sort_by(.id)|[.[].score])} else null end;
def public_declarations:
    {frames:(.frames|select(uint)//null), samples:(.samples|select(uint)//null), omitted:(.omitted|select(uint)//null),
     dropped:(.dropped|select(uint)//null), skipped:(.skipped|select(uint)//null), bytes:(.bytes|select(uint)//null),
     t:(.t|select(nn)//null), tick:(.tick|select(uint)//null), wall:(.wall|select(nn)//null),
     serialization_ms:(.serializationMs|select(nn)//null), max_serialization_frame_ms:(.maxFrameMs|select(nn)//null),
     cleanup:(if .cleanup|bo then .cleanup else null end), finished:(.status == "ok"), result:(.result|public_result)};
def public_settings:
    .settings | obj | {timelimit:(.timelimit|select(uint)//null), scorelimit:(.scorelimit|select(uint)//null),
      zonetime:(.zonetime|select(uint)//null), fill:(.fill|select(uint)//null),
      veteran:(if .difficulty|str then .difficulty == "veteran" else null end),
      potato:(if .potato|bo then .potato else null end)};
def issue($check; $name): if $check then empty else $name end;

def hp_validate:
    endswith("\n") as $lf | hp_lines as $lines | [$lines[] | select(envelope)] as $rows
    | [$rows[]|select(.row.kind == "begin")] as $begins | ($begins[0].row|obj) as $begin
    | [$rows[]|select(.row.kind == "end")] as $ends | ($ends[0].row|obj) as $end
    | [$rows[]|select(.row.run == $begin.run)] as $run_rows
    | [$run_rows[]|select(.row.kind == "frame")] as $frames
    | [$run_rows[]|select(.row.kind == "sample")] as $samples
    | ($begin|roster_map) as $roster
    | bin_details(($frames|map(select(.row.i|bin))|by_bin); ($samples|map(select(.row.i|bin))|by_bin); $begin; $roster) as $details
    | anchored_bins($details; stream_order($run_rows)) as $bins
    | ([$bins|to_entries[]|select(.key != "duplicate_samples")|.value[]] | unique) as $rejected
    | (([$lines[]|select($ends[0] == null or .line < $ends[0].line)|.bytes]|add // 0)
        - (if ($lf|not) and $ends[0] == null and ($lines|length) > 0 then 1 else 0 end)) as $bytes
    | {coverage:($bins + {
         expected_bins:300, expected_bots:10, expected_sample_rows:3000, valid_bins:(300 - ($rejected|length)),
         lines:($lines|length), begin_rows:($begins|length), end_rows:($ends|length),
         frame_rows:($frames|length), sample_rows:($samples|length), body_bytes:$bytes,
         malformed_lines:[$lines[]|select(.row == null)|.line],
         unsupported_lines:[$lines[]|select(.row != null and (envelope|not))|.line],
         foreign_run_lines:[$rows[]|select(.row.run != $begin.run)|.line],
         out_of_range_lines:[($frames[], $samples[])|select(.row.i|bin|not)|.line],
         jitter:jitter($details), settings:($begin|public_settings), reported:($end|public_declarations),
         fields:([$samples[].row]|flag_coverage), events:{bullet_hook_rows:([$samples[].row|select(.bullets|uint)]|length),
           death_hook_rows:([$samples[].row|select(.deathEvents|uint)]|length),
           bullet_hook_calls_reported:([$samples[].row.bullets|select(uint)]|add),
           deaths_reported:([$samples[].row.deathEvents|select(uint)]|add),
           standalone_events:"not in this profile", scope:"observed sample rows, including duplicates if supplied"},
         errors:[issue($lf; "missing_final_lf"),
            issue((($begins|length) == 1 and ($ends|length) == 1 and $begins[0].line == 1 and $ends[0].line == ($lines|length)); "boundaries"),
            issue(($begin|header_context); "header_context"), issue(($begin.roster|roster_valid); "header_roster"),
            issue(($end|finish_valid($begin; ($frames[-1].row|obj))); "finish"),
            issue(($end|declarations_valid(($frames|length); ($samples|length))); "reported_counts"),
            issue(($end.bytes == $bytes and $bytes <= 8388608); "bytes"),
            issue(($lines|length <= 8000); "row_cap"),
            issue(([$details[].frame.visit|select(posint)]|unique) == [1,2,3,4,5]; "visit_coverage")]
       }), $details, $roster}
    | .coverage as $cov
    | .status = (if $cov.valid_bins == 300 and
        ([$cov.errors[], $cov.malformed_lines[], $cov.unsupported_lines[], $cov.foreign_run_lines[], $cov.out_of_range_lines[]]|length) == 0
        then "complete" else "incomplete" end);
