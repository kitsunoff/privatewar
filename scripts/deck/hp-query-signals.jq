# Allowlisted built-in behaviour names; arbitrary addon IDs and reason strings may be private.
def public_action:
    if one_of(["attack_device","camp","fight","hunt","idle","melee","objective","reload_cover","retaliate",
        "search","take_cover","third_party","throw_equipment","use_stim","use_streak"]) then .
    elif str then "other" else null end;
def reason_class:
    if type != "string" or length == 0 then null
    elif one_of(["min run", "committed", "no candidate", "idle"]) then .
    elif startswith("resumed: ") then "resume"
    elif test("^[a-z]+ w=[0-9]+\\.[0-9]+, 1 of [0-9]+ near-best$") then "near-best"
    else "other" end;
def threat:
    if fresh_contact then "visible"
    elif (.visibleCount|posint) then "cached_visible_count_only"
    elif (contact_obj|.visible|bo) and (contact_obj|.age|nn) then "nonfresh_or_remembered"
    elif .visibleCount == 0 then "none_cached_visible" else "unknown" end;
def reload_state:
    if (.cachedReloading|bo) then .cachedReloading else null end;
def goal_status:
    .goal|obj|.status | if one_of(["moving","arrived","failed","unreachable"]) then . else null end;
def stuck_rung: .goal|obj|.stuckRung | if uint then . else null end;
def to_sample($frame; $roster):
    . as $s | . + {bot:$roster[(.id|tostring)].bot, life_status:life_status, moving:moving,
        threat:threat, public_action:(.action|public_action), reason_class:(.reason|reason_class),
        zone_distance:range_xy(.p;$frame.center), goal_distance:range_3d(.p;goal_point),
        projected_goal_distance:range_3d(.p;projected_goal),
        order_distance:range_3d(.p;order_point)}
    | inside($frame) as $inside | . + {inside:$inside, location:location($inside),
        radial_band:(if $inside and .life_status == "active" then radial_band(.zone_distance;$frame.radius) else null end),
        sector:(if $inside and .life_status == "active" then angular_sector($frame.center;.p) else null end)}
    | if .life_status != "active" then . else . + angles_from_yaw + {lateral_eye:lateral_eye,
        lateral_waypoint:lateral_waypoint, goal_status:goal_status, stuck_rung:stuck_rung} end;

def goal_history($p):
    if (.goal|obj|.instance|posint) and .goal.instance == ($p.goal|obj|.instance) then
        {goal_progress:
          (if (projected_goal|vec) and projected_goal == ($p|projected_goal) and
              (.projected_goal_distance|num) and ($p.projected_goal_distance|num) then
                  $p.projected_goal_distance - .projected_goal_distance
          elif (projected_goal|vec|not) and ($p|projected_goal|vec|not) and
              goal_point == ($p|goal_point) and (.goal_distance|num) and ($p.goal_distance|num) then
                  $p.goal_distance - .goal_distance
          else null end),
         observed_repath_counter_change:(if (.goal.repaths|uint) and ($p.goal.repaths|uint) then .goal.repaths - $p.goal.repaths else null end)}
    else {} end;

def previous_signals($p):
    if $p != null and .life_status == "active" and $p.life_status == "active" and
       .life == $p.life and .i == $p.i + 1 and ((.deathEvents|posint)|not) then
        . + {bullet_interval:(if .bullets|uint then .bullets else null end),
             action_changed:(if (.public_action|str) and ($p.public_action|str) and
                               .public_action != "other" and $p.public_action != "other" then .public_action != $p.public_action else null end)} + goal_history($p)
    else . end;
def with_history:
    group_by(.bot) | [ .[] | sort_by(.i) | . as $sorted | to_entries[] |
      .key as $n | .value | previous_signals(if $n > 0 then $sorted[$n-1] else null end) ] | sort_by(.i,.bot);

def histogram(f): group_by(f) | map({value:(.[0]|f),samples:length});
def motion_summary:
    {samples:length, eye_velocity_deg:([.[].eye_velocity_deg]|stats), eye_waypoint_deg:([.[].eye_waypoint_deg]|stats),
     eye_contact_deg:([.[].eye_contact_deg]|stats), ladder:bool_counts(.ladder),
     cached_reloading:bool_counts(reload_state), goal_progress:([.[].goal_progress]|stats),
     goal_status:histogram(.goal_status), stuck_rung:([.[].stuck_rung]|stats),
     goal_repath_delta:([.[].observed_repath_counter_change | if nn then . else null end]|stats),
     goal_repath_counter_decreased:bool_counts(if .observed_repath_counter_change|num then .observed_repath_counter_change < 0 else null end)};
def gaze:
    [ .[] | select(.moving == true) ] as $moving
    | ($moving|motion_summary) + {eligible_motion:bool_counts(.moving),
       strata:($moving|group_by([.location,.public_action,.threat,(.ladder|category),(reload_state|category)])|map(
         {location:.[0].location, action:.[0].public_action, threat:.[0].threat,
          ladder_state:(.[0].ladder|category), reload_state:(.[0]|reload_state|category)} + motion_summary))};

def combat:
    {samples:length, attack_intent:bool_counts(.attackIntent), attack_held:bool_counts(.attackHeld),
     attack_intent_without_held:bool_counts(if (.attackIntent|bo) and (.attackHeld|bo) then .attackIntent and (.attackHeld|not) else null end),
     aim_owns_view:bool_counts(.aimOwnsView), aim_fire:bool_counts(.aim|obj|.fire), aim_error:([.[]|.aim|obj|.err]|stats),
     cached_reloading:bool_counts(reload_state), reload_held:bool_counts(.reloadHeld),
     target_present:bool_counts(target_state), contact_matches_target:bool_counts(contact_obj|.chosenTarget),
     visible_count:([.[].visibleCount|if uint then . else null end]|stats), contacts_truncated:bool_counts(.contactsTruncated),
     cached_visible_contact:bool_counts(contact_obj|.visible), contact_age:([.[]|contact_obj|.age]|stats),
     bullet_intervals:([.[].bullet_interval]|stats), hook_calls:([.[].bullet_interval|select(uint)]|add),
     previous_interval_hook:bool_counts(if .bullet_interval|uint then .bullet_interval > 0 else null end)};
def cover:
    [ .[] | select(.moving == true and (.public_action|one_of(["take_cover","reload_cover"]))) ]
    | group_by([.public_action,(.sprint|category),.threat])
    | map({action:.[0].public_action, sprint:(.[0].sprint|category), threat:.[0].threat,
           lateral_speed_to_eye:([.[].lateral_eye]|stats), lateral_speed_to_waypoint:([.[].lateral_waypoint]|stats),
           cover_cache_age:([.[]|.cover|obj|.age]|stats)} + combat);

def cache_evidence:
    [ .[]|.eval|arr|.[]|select(eval_row) ] as $candidates
    | {observed:bool_counts(brain_scores), truncated:bool_counts(.evalTruncated),
       action_in_cache:bool_counts(if brain_scores and (.action|str) then .action as $id | any(.eval[]; .[0] == $id) else null end),
       ineligible_candidates:([.[]|.evalIneligible|arr|.[] | select(type == "array" and length == 3 and (.[0]|str) and (.[1]|nn) and (.[2]|nn))]|length),
       eval:{total_candidates:($candidates|length), fresh_candidates:([$candidates[]|select(.[3] <= 1)]|length),
             stale_candidates:([$candidates[]|select(.[3] > 1)]|length), age:([$candidates[][3]]|stats)},
       action_changes:bool_counts(.action_changed), actions:histogram(.public_action), reasons:histogram(.reason_class)};
def public_eval:
    .eval | if type == "array" then [ .[] | select(eval_row) |
        {action:(.[0]|public_action), rank:.[1], weight:.[2], age:.[3]} ] else null end;
def timeline_row:
    clock_tuple + {bot,life,life_status,location, moving, speed:horizontal_speed, action:.public_action, reason:.reason_class,
        stack:(.stack|if type == "array" then map(public_action) else null end), eval:public_eval,
        eval_truncated:(if .evalTruncated|bo then .evalTruncated else null end), action_changed,
        inside, zone_distance, order_distance, goal_distance, projected_goal_distance, goal_progress,
        goal_status, stuck_rung, observed_repath_counter_change,
        eye_velocity_deg, eye_waypoint_deg, eye_contact_deg, lateral_eye, lateral_waypoint,
        threat, ladder:(if .ladder|bo then .ladder else null end), cached_reloading:reload_state,
        target_present:target_state, visible_contacts:(.visibleCount|select(uint)//null),
        contact_age:(contact_obj|.age|select(nn)//null), contact_matches_target:(contact_obj|if .chosenTarget|bo then .chosenTarget else null end),
        sprint:(if .sprint|bo then .sprint else null end), aim_owns_view:(if .aimOwnsView|bo then .aimOwnsView else null end),
        aim_fire:(.aim|obj|if .fire|bo then .fire else null end), aim_error:(.aim|obj|.err|select(nn)//null),
        attack_intent:(if .attackIntent|bo then .attackIntent else null end), attack_held:(if .attackHeld|bo then .attackHeld else null end),
        previous_interval_hook_calls:.bullet_interval};
