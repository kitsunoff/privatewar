def distribution(f; $center):
    {distance_from_center:([.[]|range_xy(f;$center)]|stats),
     pair_distance:([pair_list|range_xy((.[0]|f);(.[1]|f))]|stats)};
def matched_spacing(f):
    [ .[] | [.bots[]|select(.life_status == "active")] | pair_list |
      {feet:range_xy(.[0].p;.[1].p), assigned:range_xy((.[0]|f);(.[1]|f))} ]
    | map(if (.feet|num) and (.assigned|num) then . else {feet:null, assigned:null} end)
    | {feet:([.[].feet]|stats), assigned:([.[].assigned]|stats)};
def dispersion($series):
    [$series[]| .frame.center as $center | [.bots[]|select(.life_status == "active")] as $active
     | {feet:($active|distribution(.p;$center)), order:($active|distribution(order_point;$center)),
        goal:($active|distribution(goal_point;$center)), projected_goal:($active|distribution(projected_goal;$center))}] as $all
    | [$series[]|.bots[]|select(.life_status == "active")] as $bots
    | def pool($metric):
        {total:([$metric[].total]|add // 0), known:([$metric[].known]|add // 0),
         mean:([$metric[]|select(.known > 0)|.mean * .known]|add // 0)}
        | .unknown = .total - .known | .mean = (if .known > 0 then .mean / .known else null end);
      reduce ["feet","order","goal","projected_goal"][] as $kind ({feet_to_order:([$bots[].order_distance]|stats),
           feet_to_goal:([$bots[].goal_distance]|stats), goal_to_order:([$bots[]|range_3d(goal_point;order_point)]|stats),
           feet_to_projected_goal:([$bots[].projected_goal_distance]|stats),
           paired_order:($series|matched_spacing(order_point)), paired_goal:($series|matched_spacing(goal_point)),
           paired_projected_goal:($series|matched_spacing(projected_goal))}; .[$kind] = {
           distance_from_center:pool([$all[][$kind].distance_from_center]), pair_distance:pool([$all[][$kind].pair_distance])});
def presence_count: if all(.bots[]; .inside|bo) then [.bots[]|select(.inside)]|length else null end;
def occupancy($series; $active):
    [$active[]|select(.inside == true)] as $insiders
    | [$series[]|presence_count] as $counts
    | {active_samples:($active|length), known:([$active[]|select(.inside|bo)]|length), inside:($insiders|length),
       first_entry:(if ($insiders|length) == 0 then null else
         $insiders[0] | clock_tuple + {seconds_after_scheduled_rotation:(.t - ($series[0].frame.visit-1)*60)} end),
       occupancy_frames:($counts|stats), distribution:($counts|histogram(.)),
       radial_bands:($insiders|histogram(.radial_band)), sectors:($insiders|histogram(.sector)),
       occupied_sectors_per_observed_frame:([$series[] | if all(.bots[];.inside|bo) then
         ([.bots[]|select(.inside and .sector != null)|.sector]|unique|length) else null end]|stats),
       dwell:($insiders|dwell)} | .unknown = .active_samples - .known;

def revision_evidence($series):
    [$series[] | .frame as $frame | .bots[] | select(.life_status == "active") |
     .order | obj | if (.revision|uint) and (.id|str) then
         .revision == $frame.visit and .id == ("hp_" + ($frame.generation|tostring) + "_" + ($frame.visit|tostring))
     else null end]
    | bool_counts(.);
def scheduler_summary:
    [.[]|.frame.scheduler|obj] | {last_tick_ms:([.[].lastTickMs]|stats), max_tick_ms:([.[].maxTickMs]|stats),
      brain_runs:([.[].brainRuns]|stats), queued:([.[].queued]|stats), deferred:([.[].deferred]|stats),
      over_budget_ticks:([.[].overBudgetTicks]|stats), errors:([.[].errors]|stats)};
def visit_state:
    {first:(.[0].frame|clock_tuple), last:(.[-1].frame|clock_tuple), observed_bins:length, zone:.[0].frame.zone,
     visit:.[0].frame.visit,
     live_footprint:{empty:bool_counts(presence_count | if . == null then null else . == 0 end),
       contested:bool_counts(if all(.bots[];.inside|bo) then
          any(.bots[];.inside == true and .team == 1) and any(.bots[];.inside == true and .team == 2)
          else null end)},
     authoritative:{contested:bool_counts(.frame.contested), control:histogram(.frame.control),
       score_first:.[0].frame.score, score_last:.[-1].frame.score,
       score_delta:[range(2) as $team | .[-1].frame.score[$team] - .[0].frame.score[$team]], score_intervals:(length-1)},
     scheduler:scheduler_summary};
def team_summary($team; $timeline):
    map(.bots |= map(select(.team == $team))) as $series
    | [$series[].bots[]]|with_history as $all
    | [$all[]|select(.life_status == "active")] as $active
    | {team:$team, life_status:($all|histogram(.life_status)),
       occupancy:occupancy($series;$active), dispersion:(dispersion($series) + {order_matches_active_visit:revision_evidence($series)}),
       proximity:($series|proximity), gaze:($active|gaze), combat:($active|combat), cover:($active|cover),
       utility:($active|cache_evidence)}
    | if $timeline then . + {timeline:($all|map(timeline_row))} else . end;
def hp_visits($roster; $timeline):
    map(.frame as $f | {frame:$f, i:$f.i, bots:[.samples[]|to_sample($f;$roster)]})
    | group_by(.frame.visit) | map(visit_state + {teams:[team_summary(1;$timeline), team_summary(2;$timeline)]});

def hp_limits:
    ["One-second bin observations, not continuous state; no backfill, interpolation, between-bin shots, or camera verdict.",
     "Pair thresholds 72/15, 96/20 and 120/30 use planar distance/degrees, motion at least 25 units/s and a 32-unit height proxy. Floors, walls, narrow lanes, collision and spawn funnels are not measured.",
     "Rows and dwell are sequences of at least three aligned samples for pair episodes; dwell counts observed bins, not occupied seconds. Off-site motion is not necessarily objective transit.",
     "Gaze metrics use wrapped horizontal yaw. Ladder and cached reload are separate strata; glances, turns, stun and input recovery are not reconstructed.",
     "Sampled goal status, stuck rung and repath counter changes are navigation evidence, not physical obstruction, completed paths or continuous time spent stuck.",
     "Cylinder uses quantized feet and inclusive bounds. On the rim quantization can disagree with engine presence. Scores are observed within one visit; cross-visit and terminal differences are not attributed.",
     "Order point, original goal, projected navigation goal, and feet are separate. Goal progress compares consecutive same-life samples with an unchanged goal instance and point. Order/goal alignment does not prove a dedicated slot.",
     "Cover strata mean sampled moving take_cover/reload_cover behaviour, not verified cover entry or destination; cached contact (age <= 1 s) is not current muzzle LOS. Target selection and recognized contacts are distinct.",
     "Attack intent/held and aim debug are sampled; bullet hooks are preceding intervals, not confirmed shots or hits. The analysis excludes boundary/life-crossing intervals, and cache/bullet timing cannot prove a failed fire opportunity.",
     "Utility ranks, weights, ages and reasons are cached evidence, not current ready sets, selection rolls or transition logs. Age > 1 s is a diagnostic split, not confirmed stale eligibility.",
     "Opaque bot labels are local to one capture. Coordinates, raw IDs, build/run strings, external action IDs and free-form reasons are not reported. Use matched controlled runs for follow-up; correlation is not causation."];

hp_validate | .roster as $roster | {schema:2, profile:"hardpoint", status, coverage, limitations:hp_limits,
    visits:(if .status == "complete" then .details|hp_visits($roster;$timeline) else [] end)}
| if .status == "complete" then . else ., (""|halt_error(1)) end
