---@meta

---@class PW.CardChoiceFacts
---@field previous? string previously resolved card
---@field registered fun(id: string): boolean
---@field enabled fun(id: string): boolean
---@field unlocked fun(id: string): boolean

---Snapshot, not an entity reference; an empty card id has no artwork.
---@class PW.KillCardState
---@field name string victim nickname, at most 32 bytes on the wire
---@field card string card id, at most 32 bytes on the wire
---@field bot boolean whether the victim is a bot

---@class PW.CardWriter
---@field WriteString fun(value: string)
---@field WriteBool fun(value: boolean)

---@class PW.CardReader
---@field ReadUInt fun(bits: integer): integer
---@field ReadBool fun(): boolean

---@class PW.CardServerEdges
---@field find fun(id: string): PW.CallingCard?
---@field enabledIds fun(): string[] sorted, wire-safe card ids
---@field unlocked fun(ply: Player, id: string): boolean
---@field phase fun(): string
---@field isPlayer fun(entity: Entity): boolean
---@field isEnemy fun(attacker: Player, victim: Player): boolean
---@field rng fun(): number
---@field send fun(channel: string, killer: Player, state: PW.KillCardState)

---@class PW.CallingCardsStore
---@field io PW.CardServerEdges
---@field requested table<Player, string> the last well-formed requested choice, weak keys
---@field bots table<Player, string> the bot's session choice, weak keys

---@class PW.CardBanner
---@field packet? PW.KillCardState
---@field startedAt? number real time

---@alias PW.CardPlateStyle "art"|"icon"|"missing"

---@class PW.CardPlate
---@field style PW.CardPlateStyle
---@field title string card name (empty for a plain plate)
---@field rarity string rarity token or "neutral"
---@field width? number native icon width
---@field height? number native icon height
---@field material? IMaterial client-side cached material

---@class PW.CardPainter
---@field plate fun(rarity: string, x: number, y: number, w: number, h: number)
---@field art fun(card: PW.CardPlate, x: number, y: number, w: number, h: number)
---@field gradient fun(x: number, y: number, w: number, h: number, alpha: number)
---@field text fun(name: string, label: string, fallback: string, x: number, y: number, w: number, h: number)

---@alias PW.CardSettingWrite fun(key: string, value: string): boolean

---Calling cards (06-progression.md d.6, 09-hud.md d.2). Underscored fields are internal.
---@class PW.CallingCardsLib
---@field Default string default card id
---@field ChoiceNet string choice channel (client to server)
---@field KillNet string kill banner channel (server to killer)
---@field ChoiceMaxLen integer wrapper byte limit for the selection channel
---@field CardKey string the NW2 string holding a player's effective, server-validated card id
---@field PlayerCard fun(ply: Player): string? the shown card of a player: registered and enabled, else nil
---@field _ShownCard fun(raw: any, find: fun(id: string): PW.CallingCard?): string? re-validates a published id
---@field _ThumbRect fun(right: number, top: number, rowH: number, inset: number): number, number, number, number 4:1
---@field _PaintThumb fun(card: PW.CardPlate, draw: PW.CardPainter, rect: PW.UIRect) art only, no text or gradient
---@field _Active fun(): boolean
---@field _ValidChoice fun(id: any): boolean
---@field _CardDefinition fun(id: string): PW.CallingCard? includes disabled definitions
---@field _Resolve fun(id: any, facts: PW.CardChoiceFacts): string
---@field _BotCard fun(sortedIds: string[], rng: fun(): number): string?
---@field _VictimName fun(name: string): string
---@field _ReadChoice fun(reader: PW.CardReader, bits: integer): string?
---@field _Encode fun(state: PW.KillCardState, writer: PW.CardWriter)
---@field _Decode fun(reader: PW.CardReader, bits: integer): PW.KillCardState?
---@field _NewStore? fun(io?: PW.CardServerEdges): PW.CallingCardsStore
---@field _Store? PW.CallingCardsStore
---@field _OnChoice? fun(store: PW.CallingCardsStore, ply: Player, choice: any): boolean
---@field _OnSpawn? fun(store: PW.CallingCardsStore, ply: Player)
---@field _OnKill? fun(store: PW.CallingCardsStore, victim: Player, attacker: Entity)
---@field _OnUnlocksChanged? fun(store: PW.CallingCardsStore, ply: Player) re-resolves a human's published card
---@field _BannerAlpha? fun(startedAt: number, now: number, fadeIn: number, hold: number, fadeOut: number): number
---@field _BannerRect? fun(scrW: number, scrH: number, scale: number): number, number, number, number
---@field _PushBanner? fun(banner: PW.CardBanner, packet: PW.KillCardState, now: number)
---@field _VisibleAlpha? fun(banner: PW.CardBanner, enabled: boolean, now: number): number
---@field _PlateStyle? fun(hasMaterial: boolean, width: number, height: number): PW.CardPlateStyle
---@field _PaintPlate? fun(card: PW.CardPlate, draw: PW.CardPainter, name: string, label: string, rect: PW.UIRect)
---@field LocalChoice? fun(): string client: the archived selection, before server validation
---@field _PlateFor? fun(id: string): PW.CardPlate client: cached art or a fallback plate
---@field _FitName? fun(name: string, width: number): string client: fit a name into the plate's text area
---@field _DrawPlate? fun(card: PW.CardPlate, name: string, label: string, rect: PW.UIRect, alpha: number)
---@field _DrawBanner? fun() client: paint the current kill banner without rebuilding its display state
---@field DrawThumb? fun(id: string, rect: PW.UIRect) client: paint a card thumbnail from the cached plate
---@field _PickerCard? fun(id: string, name: string, requirement: PW.UnlockRequirement): PW.UICard
---@field _SelectPickerCard? fun(rows: PW.UICard[], id: string, write: PW.CardSettingWrite): boolean
---@field _PushPicker? fun(model: PW.UIRouterModel): boolean
---@field _PickerCards? fun(): PW.UICard[] client: enabled card rows with current unlock requirements
---@field Choose? fun(id: string): boolean client: authorizes and writes a calling-card preference
---@field OpenPicker? fun() client: pushes the calling-card picker on the LOADOUT tab

---@class PW
---@field CallingCards? PW.CallingCardsLib
