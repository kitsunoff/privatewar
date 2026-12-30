# Small typed predicates: absent/invalid optional fields are not negative observations.
def obj: if type == "object" then . else {} end;
def arr: if type == "array" then . else [] end;
def num: if type == "number" then isfinite else false end;
def nn: num and . >= 0;
def uint: nn and floor == .;
def posint: uint and . > 0;
def bo: type == "boolean";
def str: type == "string" and length > 0;
def tuple($n): type == "array" and length == $n and all(.[]; num);
def vec: tuple(3);
def angles: tuple(2);
def within($a; $b; $eps): if ($a|num) and ($b|num) then (($a-$b)|fabs) <= $eps else false end;
def one_of($set): . as $x | ($set | index($x)) != null;
def team: . == 1 or . == 2;
def zone_names: ["Middle", "BombsiteA", "House", "Alley", "Middle"];
def bin: uint and . < 300;
def bot_label($slot): "B" + (if $slot < 9 then "0" else "" end) + (($slot + 1)|tostring);
def order_point: .order | obj | .p;
def goal_point: .goal | obj | .p;
def projected_goal: .goal | obj | .projected;
def life_status:
    if .alive == false then "dead"
    elif .spectating == true or ((.observer|uint) and .observer != 0) then "observing"
    elif .alive == true and .observer == 0 and .spectating == false then "active"
    else "unknown" end;
def eval_row:
    type == "array" and length == 4 and (.[0]|str) and (.[1]|num) and (.[2]|nn) and (.[3]|nn);
def brain_scores: .eval | type == "array" and all(.[]; eval_row);
def target_state:
    if (.hasTarget|bo) then .hasTarget elif (.target|posint) then true else null end;
def contact_obj: .contact | obj;
def fresh_contact: contact_obj | (.visible == true and (.age|nn) and .age <= 1 and (.source|str));
def flags:
    {pos:(.p|vec), velocity:(.v|vec), eye:(.eye|angles), observer:(.observer|uint),
     spectating:(.spectating|bo), action:(.action|str), reason:(.reason|str), stack:(.stack | type == "array" and all(.[]; str)),
     eval:brain_scores, eval_truncated:(.evalTruncated|bo), aim_ownership:(.aimOwnsView|bo),
     sprint:(.sprint|bo), ladder:(.ladder|bo), reload:(.cachedReloading|bo), reload_held:(.reloadHeld|bo),
     attack_intent:(.attackIntent|bo), attack_held:(.attackHeld|bo), bullets:(.bullets|uint), death_events:(.deathEvents|uint),
     target:(target_state|bo), visibility_count:(.visibleCount|uint),
     contact_pos:(contact_obj|.p|vec), contact_age:(contact_obj|.age|nn), contact_visible:(contact_obj|.visible|bo),
     aim_fire:(.aim|obj|.fire|bo), aim_error:(.aim|obj|.err|nn),
     order:(order_point|vec), goal:(goal_point|vec), projected_goal:(projected_goal|vec), waypoint:(.waypoint|vec),
     goal_status:(.goal|obj|.status|str), goal_repaths:(.goal|obj|.repaths|uint), stuck_rung:(.goal|obj|.stuckRung|uint)};
def flag_coverage:
    length as $total | reduce (.[]|flags|to_entries[]|select(.value)|.key) as $key
          (({}|flags|map_values(0)); .[$key] += 1)
    | map_values({known:., unknown:($total-.)});
def bool_counts(f):
    [ .[] | f ] as $test | {total:($test|length), known:([$test[]|select(bo)]|length),
                              yes:([$test[]|select(. == true)]|length)}
    | .unknown = .total - .known;
def stats:
    length as $total | map(select(num)) | length as $known
    | {total:$total, known:$known, unknown:($total-$known), min:min,
       mean:(if $known > 0 then add / $known else null end), max:max};
def category:
    if . == true then "yes" elif . == false then "no" else "unknown" end;
