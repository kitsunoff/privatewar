---@meta

---@class PW.UILib
---@field WeaponSource fun(class: string): string cached source label for a weapon card
---@field _Ellipsize fun(text: string, maxBytes: integer): string middle ellipsis on UTF-8 boundaries
---@field _FitWeaponSource fun(text: string, width: number, measure: fun(text: string): number): string

---@class PW.UIDrawLib
---@field FitFootnote fun(text: string?, w: number): string layout-time fitting to the card width
---@field Footnote fun(text: string, w: number, h: number) paints a fitted footnote at the bottom-right
