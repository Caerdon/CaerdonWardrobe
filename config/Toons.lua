local CaerdonWardrobeConfigToons = CreateFromMixins(CaerdonWardrobeConfigPanelMixin)

local ADDON_NAME, NS = ...
local L = NS.L

-- The player's toons on this realm, as the addon's saved data knows them (CaerdonToons.lua):
-- which of a toon's professions count, and a button that removes what is saved about a toon.
--
-- Not on the Icons page: neither is the rule of one icon. A profession that counts keeps an
-- ingredient from the sell and the auction icon on the toon itself and gives the mail icon on
-- every other, and a toon that is gone is one nothing should be sent to. And not per
-- character, as the gear sets are: the choice is about one toon and is made for the others to
-- read, from whichever toon the player notices it on.

local FORGET_DIALOG = "CAERDON_WARDROBE_FORGET_TOON"

function CaerdonWardrobeConfigToons:GetTitle()
    return "Toons"
end

local function ProfessionTooltip(toon, profession)
    return "Ticked: " .. toon.name .. " is working on " .. profession.name .. ".\n\n" ..
        "Unticked: " .. profession.name .. " counts for nothing for " .. toon.name .. ". " ..
        "Its recipes keep no ingredient on " .. toon.name .. ", a recipe it could learn has no star there, " ..
        "and your other toons get no mail icon on ingredients or recipes for it."
end

local function ForgetTooltip(toon)
    return "For a toon you deleted or no longer play. Removes everything this addon has saved about " .. toon.name ..
        " on this realm: its professions and recipes, what it can learn, and what it was last seen holding. " ..
        "Nothing is marked to be mailed to it after that.\n\n" ..
        "If you play it again it is recorded anew, with every profession ticked."
end

function CaerdonWardrobeConfigToons:Register()
    self:Init()

    self:AddTitle("Toons",
        "Your toons on this realm that this addon has recorded. The mail icon (\"For another toon to use\" on the Icons page) marks what one of them can use.")

    self:AddSection("What counts for each toon")
    self:AddLabel("A ticked profession counts. On that toon, an ingredient its recipes still give skill for is kept: it gets no sell or auction icon. On your other toons, an ingredient or a recipe it can use gets the mail icon.")
    self:AddLabel("Untick a profession the toon is not working on. It then counts for nothing: the toon is treated as though it did not have it, on itself and by every other toon. A recipe it could learn has no star on it either, and gets whatever icon comes next: the mail icon where another of your toons can learn it, the sell or auction icon where none can.")
    self:AddLabel("Forget removes a toon from this list, for one you deleted or no longer play. A toon is listed once it has been played with this addon, and its professions and ranks are those of its last session.")

    local list
    list = self:AddBlockList({
        key = "toonList",
        empty = "No toon has been recorded on this realm yet.",
        blocks = function()
            local blocks = {}
            for _, toon in ipairs(CaerdonToons:GetToons()) do
                local block = { title = toon.name .. (toon.isPlayer and "  (this toon)" or ""), toon = toon, checks = {} }
                for _, profession in ipairs(toon.professions) do
                    block.checks[#block.checks + 1] = {
                        text = profession.rank and string.format("%s (%d)", profession.name, profession.rank) or profession.name,
                        checked = profession.counts,
                        tooltip = ProfessionTooltip(toon, profession),
                        profession = profession,
                    }
                end
                if #block.checks == 0 then
                    block.note = "No professions recorded."
                end
                -- Not the toon that is played: its records are in use, and it is not gone.
                if not toon.isPlayer then
                    block.button = { text = "Forget", tooltip = ForgetTooltip(toon) }
                end
                blocks[#blocks + 1] = block
            end
            return blocks
        end,
        set = function(block, check, checked)
            -- The icons follow at once: the module asks for the refresh itself.
            CaerdonToons:SetProfessionCounted(block.toon.name, check.profession.name, checked)
        end,
        press = function(block)
            if not (StaticPopupDialogs and StaticPopup_Show) then
                return
            end
            if not StaticPopupDialogs[FORGET_DIALOG] then
                StaticPopupDialogs[FORGET_DIALOG] = {
                    text = "Forget everything Caerdon Wardrobe has saved about %s on this realm?\n\nIf you play the toon again it is recorded anew.",
                    button1 = "Forget",
                    button2 = CANCEL or "Cancel",
                    OnAccept = function(_, toonName)
                        CaerdonToons:Forget(toonName)
                        list.caerdonRefresh()
                        self:UpdateHeight()
                    end,
                    timeout = 0,
                    whileDead = true,
                    hideOnEscape = true,
                    preferredIndex = 3,
                }
            end
            StaticPopup_Show(FORGET_DIALOG, block.toon.name, nil, block.toon.name)
        end,
    })

    self:FinishLayout()
end

SettingsRegistrar:AddRegistrant(function() CaerdonWardrobeConfigToons:Register() end)
