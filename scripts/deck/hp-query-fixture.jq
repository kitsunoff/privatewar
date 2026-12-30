# Synthetic schema-2 rows; test coordinates and session identifiers are invented.
def emit: tojson + "\n";
def roster: [range(1; 11) | {id:(.+100), entity:(.+200), team:(if . <= 5 then 1 else 2 end), difficulty:"veteran"}];
def active_zone:
    ["Middle", "BombsiteA", "House", "Alley", "Middle"][. - 1];
def begin:
    {schema:2, kind:"begin", run:"private-run-token", build:"0123456789abcdef0123456789abcdef01234567", map:"de_port", mode:"hardpoint",
     generation:1, playAt:100, expectedBins:300, expectedBots:10,
     settings:{timelimit:300, scorelimit:1000, zonetime:60,fill:10,difficulty:"veteran"},
     roster:roster, dict:{private:"private-dictionary-token"}};
def observer:
    {id:999, team:1002, mode:6, alive:false, solid:0, move:10, spectating:true, noDraw:true, npcNoTarget:true, notSolid:true};
def frame($i):
    (($i / 60 | floor) + 1) as $visit
    | {schema:2, kind:"frame", run:"private-run-token", i:$i, t:($i+0.01), tick:(1000+66*$i),
       wall:($i+0.02), late:0.01, phase:"LIVE", generation:1, revision:$i, visit:$visit,
       zone:($visit | active_zone), center:[5000,5000,5000], radius:160, above:96, below:16,
       deadline:400, zoneDeadline:(100 + $visit * 60), score:[$i,0], control:0, contested:false, bots:10,
       observer:observer};
def sample($frame):
    (.id-100) as $bot | $frame as {$i,$t,$tick,$run}
    | . + {schema:2, kind:"sample", $run,$i,$t,$tick, alive:true,
           observer:0, spectating:false, life:(if $bot == 1 and $i >= 6 then 2 else 1 end),
           p:[(if $bot <= 4 then 5010 + $bot*20 else 5000+$bot*100 end), 5000, (if $bot == 4 then 5110 else 5000 end)],
           v:(if $bot <= 2 then [-100,0,0] elif $bot == 3 then [0,100,0] else [0,0,0] end),
           eye:[0,179], angleIntent:[0,0], ladder:($bot == 3),
           action:(if $bot == 1 then "take_cover" else "objective" end), reason:"private-reason-token",
           stack:["objective", "take_cover"], eval:[["take_cover",30,0.8,0.1],["objective",31,1,5]], evalTruncated:($bot == 2),
           sprint:($i % 2 == 0), aimOwnsView:($i % 2 == 1), attackIntent:($i % 2 == 1),
           attackHeld:($i % 2 == 1), bullets:(if $i > 0 and $i % 2 == 0 then 1 else 0 end),
           deathEvents:(if $bot == 1 and $i == 5 then 1 else 0 end),
           target:(if $bot == 1 then 106 else null end), hasTarget:($bot == 1), visibleCount:(if $bot == 1 then 1 else 0 end),
           contact:(if $bot == 1 then {p:[5000,5000,5000],age:0.1,visible:true,source:"vision"} else null end),
           order:{p:[5100,5000,5000], id:("hp_1_" + ($frame.visit|tostring)), revision:$frame.visit},
           goal:{p:[5000+$bot*10,5000,5000],projected:[5000+$bot*12,5000,5000],instance:10,
                 status:(if $i == 3 then "failed" else "moving" end),repaths:(if $i < 3 then 0 else 1 end),stuckRung:0},
           waypoint:[5000,5000,5000]}
    | if $i == 5 and $bot == 1 then .alive = false else . end
    | if $i == 4 and $bot == 1 then del(.bullets, .aimOwnsView) else . end;
def rows:
    begin, (range(300) | frame(.) as $frame | $frame, (roster[] | sample($frame)));
[rows | emit] | add as $data
| $data, ({schema:2, kind:"end", run:"private-run-token", t:300.02, tick:20800, status:"ok",
           frames:300, samples:3000, omitted:0, bytes:($data | utf8bytelength), deadline:400,
           result:{winner:1,draw:false,reason:"Hardpoint",teams:true,standings:[{id:1,score:300},{id:2,score:0}]}, cleanup:true} | emit)
