#!/usr/bin/env bash
# Offline schema shape check; full native capture remains a separate verification.
set -o errexit -o nounset -o pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
jq --exit-status '
    . as $s |
    ($s.properties.schema.const == 1) and
    ((["schema", "kind", "run", "match", "round", "time", "tick", "phase"] - $s.required) | length == 0) and
    ((["begin", "frame", "sample", "end", "death", "phase", "round_preparing", "PW_MatchStart",
       "PW_MatchStartRefused", "PW_RoundStart", "PW_RoundPrepared", "PlayerSpawn", "PW_PlayerSpawned"]
       | sort) == ($s.properties.kind.enum | sort)) and
    ((["runElapsed", "matchElapsed", "cachedCapacity", "cachedReserve", "targetVisible", "contactAge",
       "behaviorObservedFor", "botsSkipped", "intentMove", "goalInstance", "stuckRung"] - ($s.properties | keys)) | length == 0) and
    ($s.properties.intentMove.type == "number" and $s.properties.intentMove.minimum == 0) and
    ($s.properties.goalInstance.type == "integer" and $s.properties.goalInstance.minimum == 1) and
    ($s.properties.stuckRung.type == "integer" and $s.properties.stuckRung.minimum == 0) and
    ((["begin", "sample", "frame", "end", "PlayerSpawn", "PW_PlayerSpawned", "phase"] | sort) ==
        ([$s.allOf[].if.properties.kind | if has("const") then .const else .enum[] end] | sort)) and
    all($s.allOf[].then.required[]; . as $field | $s.properties | has($field))
' "$here/runtime-sample.schema.json" >/dev/null
printf '%s\n' '[runtime-schema] v1 contract shape passed'
