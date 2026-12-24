# What's new in Caerdon Wardrobe v7.1.0

An option to keep the upgrade arrow for the best piece only, class reagents and practice locks sorted out, more say in which weapon skills you train, and safer automatic selling and mailing.

Settings are in `/caerdon`. The page and option are named with each item below.

## Upgrades

- **New, off by default: only the best upgrade for each slot keeps its arrow.** With several upgrades for one slot in your bags, the one you would put on keeps the arrow and the others lose it. A piece in your bank keeps its arrow only if it beats what is in your bags. Two rings or two trinkets both keep theirs when both are worth wearing. The other pieces still count as upgrades, so they are not marked for sale.
  - The tooltip of a piece that lost its arrow names the better one and says whether it is in your bags or your bank.
  - *Settings:* Icons page, Upgrade block, "Only on the best one for each slot" (off) and "Say in its tooltip which piece is better" (on).
- **Notes on an upgrade line have their own row.** What a gain was compared with, such as the weapon in your other hand, now stands under the number.

## What to keep and what to sell

- **Class reagents:** a reagent your own class's spells use is kept and gets no sell or auction icon. One that only another class uses gets the sell icon, or the auction icon if it is worth more there. The addon learns which class uses what from your toons' spellbooks, and from the class trainer when you visit one.
- **Some crafting materials the game files as junk,** such as Coarse Gorilla Hair on WoW Forever, are now treated as materials when a recipe of one of your toons uses them. They can get the mail icon for the toon that needs them.
- **Practice locks** show the locked icon until you pick them, then the sell icon. If a Craftsman's Writ still wants one, one is kept for it with the quest icon. Your own item rules come first, as always.

## Weapon skills (WoW Forever)

- **Choose which weapon skills each character trains.** Untick a skill and its weapons are judged like any others.
- **Stop training a little short of the cap** if you don't want to keep a weapon for the last few points.
- *Settings:* Icons page, "A weapon to train with" block, the list of weapon skills and "Stop training".

## Automatic selling and mailing

- **They now only take what was in your bags when the window opened.** Anything you buy, take from your mail or move while it is open stays in the list for you to click.
- **Fixed:** automatic mailing could fail when the mailbox had just opened, and then skip that toon until you logged in again or reloaded.

## Daylight UI (WoW Forever)

- **Updated for Daylight UI 3.0.1.** Icons in its auction house, mailbox, quest and profession windows need that version or newer, so update it if they are missing.
- Upgrade gains on its item comparison show as labels in its own style.

## Also fixed

- The debug window (`/cdebug`) no longer fails on a pet.

# What was new in v7.0.1

Materials for a quest item you craft are kept, and two fixes for Waylaid Crates on WoW Forever.

- **Materials for a quest you craft for are kept.** When a quest in your log asks for something one of your recipes makes, such as the elixir for a Craftsman's Writ, the materials it takes get the quest icon instead of the sell or mail icon, so the sell and mail lists leave them alone. The tooltip names the quest with how many you have and how many you need, and only as many as the crafting takes are kept. At the auction house they show the quest icon while you have fewer than you need. Once you have made the item, any materials left over go back to their usual icon.
  - For a recipe that makes several at a time, open its profession window once so the addon knows how many each craft gives. Until then it counts one per craft, so it may keep a few more than needed.
- **WoW Forever, Waylaid Crates:** with more than one of the same crate, every row in the crate's tooltip now shows what all of them need. Before, one row could count both crates and the next only one. Hold Shift to see what a single crate needs.
- **WoW Forever, Waylaid Crates:** a quest you have not picked up no longer claims goods a crate needs, so the crate gets its star as soon as you have a full bundle. Quests in your log still come first.

# What was new in v7.0.0

A big update for both World of Warcraft (Retail) and WoW Forever. Caerdon Wardrobe can now clear out your bags for you at a vendor and a mailbox, has icon themes, lets you set your own rule for any item, and knows a lot more about what is safe to sell.

**After updating:** open each profession window once on each of your toons. The addon notes a little more about your recipes now, and a few of the new choices wait until it has seen every profession.

Everything new can be switched or set in the settings (`/caerdon`). The page and option are named with each item below.

## Sell and mail with one click

- **At a vendor, a list of everything with the sell icon.** Each row says why it is one to sell and what it brings. **Sell** sells a batch, never more than the vendor's buyback can hold, so anything sold can still be bought back during the visit. **Keep** on a row keeps that item from then on. Buy something back and you are asked whether to keep it in future.
- **At a mailbox, a list of everything with the mail icon,** sorted by the toon each pile goes to. **Send** mails one toon its things, **Send all** mails everyone. A row's menu sends a pile to a different toon.
- **Both can also work by themselves** when the window opens. Both are off until you switch them on. The automatic mailing only sends to characters the game lists on your account, and holds back when the postage would be a noticeable share of your money.
- **WoW Forever:** selling a piece teaches its look there, so bound gear with a look you still need (and that is no upgrade) is on the sell list too, with its star.
- The lists stay where you drag them.
- *Settings:* Icons page, "Actions" in the Sellable block ("List them at a vendor, with a button that sells them", "Sell them at a vendor automatically") and in the mail icon's block ("List them at a mailbox, with buttons that mail them", "Mail them at a mailbox automatically"). With a list switched off, `/caerdon sell` or `/caerdon mail` still opens it.

## Your own rules for an item

- **Tell the addon what to do with an item:** always keep it, always sell it, or always mail it to one of your toons, and optionally how many to keep in your bags. A kept item never gets the sell, auction or mail icon; one you said to sell or mail always does.
- Set rules on the new **Items** page of the settings, with `/caerdon keep` (a window beside your bags to drop items on), or with the new key binding **Choose Item Rule** (under Caerdon Addons in the game's key bindings), which opens a menu for the item under your mouse.
- An item with a rule has a pin in its tooltip saying so (Items page: "Show my rule in an item's tooltip").

## Icon themes

- **Eight new looks for the icons:** Emblem, Sticker, Rune, Neon, Ink, Minted, Jelly and High Contrast. Classic is the game's own art and stays the default.
- Every icon has a large picture for the slot and a small one for corner marks and tooltip rows, and each profession has its own picture. Icons that say two things at once (a star with a quest mark, an arrow on a gear set) are drawn as one picture.
- *Settings:* Display page, "Theme", with sample slots that show your choice.

## The icon for where you are

- **At a vendor the sell icon stands out, at the auction house the auction icon, at a mailbox the mail icon.** They are drawn at full size and are the ones that move on your items, while everything else stays still until you leave.
- *Settings:* the movement follows "Animate icons" on the Display page.

## Settings

- **The Icons page is rebuilt** to be read at a glance: each icon block is one line and a row of its forms, with the details in hover text. An icon you have switched off is shown faded, and its hover text says which option turned it off.
- **New Toons page:** all your toons on the realm with their professions. For each profession, choose which recipes a toon keeps materials for: the ones that still give skill, its favorites, every recipe it knows, every recipe there is, or nothing. A default at the top covers every profession you leave alone. A toon you have deleted can be forgotten here.
- **New Items page** for your item rules (see above).

## Professions and ingredients

- **Ingredients follow your choices on the Toons page,** both for this toon's sell icon and for the mail icon on what another toon wants. A recipe marked as a favorite in the game's recipe list always counts, and so does whatever makes an ingredient for a recipe that counts.
- **Ingredients this toon keeps for its own recipes:** tooltip rows name the recipes, and a mark with the profession's icon can be put on the item (off by default). *Settings:* top of the Toons page, "Their recipe in the tooltip" (on) and "Their profession's icon" (off).
- **New, off by default:** trade goods that no recipe of any of your toons takes get the sell icon. It waits until every profession of every toon has been opened once, and the option says how many are still to go. *Settings:* Icons page, Sellable block, "Trade goods none of my toons have a use for".
- A profession set to "Nothing" for a toon on the Toons page no longer gets its materials mailed to that toon or keeps them from being sold.

## Safe to sell

- **A tooltip line says why an item is one to sell,** such as "Not an upgrade" or "Outgrown by your recipes". *Settings:* Icons page, Sellable block, "Say in its tooltip why it is one to sell" (on).
- **Healing and mana potions:** a full stack of your best of each is kept, and older potions beyond that get the sell icon. **Bandages** work the same way. *Settings:* Icons page, Sellable block, "Healing and mana potions I have outgrown" and "Bandages I have outgrown" (both on).
- **Food and drink:** of several that are just as good, the one you have the most of is kept and the odd pieces are marked. This is part of "Food and drink I have outgrown" in the Sellable block.
- **Soulbound recipes** of a profession you do not have are marked once both of your primary profession slots are taken. *Settings:* Icons page, Sellable block, "Soulbound recipes of a profession I do not have" (on); switch it off if you are planning to change professions.
- **No longer marked to sell:** trinkets with a use or an effect (just for having a lower item level), gear with an effect the tooltip does not show (like the Argent Dawn Commission), and quest props that are technically gear (like the Torch of Retribution).
- A weapon skill bonus on a piece ("Increased Two-Handed Maces +1") is treated as a stat and no longer keeps it from being marked.

## Quests

- **The tooltip names the quests** an item with the quest icon is for, with each quest's level and how many it takes, and a last line such as "Collected for quests 7/25". *Settings:* Icons page, quest block, "List the quests in the item's tooltip" and "Show in the item's tooltip how many you have collected for quests" (both on).
- **Only the stacks you need keep the quest icon.** If a quest takes two of something and you carry twenty-three, the spare stack is judged on its own and may be one to sell, auction or mail.
- **Reputation turn-ins:** a quest that is only offered up to a certain standing stops counting once you are past it, and the tooltip shows your standing against the quest's limit (with the quest list above).
- **Factions you have moved to Inactive** in the reputation window no longer keep quest items: setting the faction back to active brings the quest icon back. Their turn-in items are marked to sell, or to mail where another of your toons is still working on that faction. *Settings:* the mail side is in the mail icon's block, "Quest items of a faction this toon is not working on".
- A quest item no quest is known for keeps its quest icon and says "Quest unknown" in its tooltip. It is never marked to sell just because nothing is known about it.
- When both AllTheThings and QuestieDB are installed, AllTheThings now decides for the quests it knows. Caerdon Wardrobe is also ready for the upcoming QuestieDB releases that change how other addons reach its data.

## Auction house

- **Auction prices from Daylight UI's Auction House** as well as from Auctionator. With both installed, the better reading is used.
- **The tooltip says what the auction icon is based on:** how many, at what price each, and how much more than a vendor would pay. *Settings:* Icons page, auction block, "Say in its tooltip what it would bring" (on).
- **Spare stacks are judged on their own.** A spare potion beside the stack you keep is no longer marked to auction on the strength of the whole pile.
- **Consumables** can be left out of the auction icon, so they keep the sell icon. *Settings:* auction block, "On food, potions and other consumables" (on).
- **New, off by default:** the auction and vendor price in every item's tooltip, for the whole stack or for one while Shift is held. *Settings:* auction block, "Show the auction and vendor price in every item's tooltip". It is greyed out while Auctionator's or Daylight UI's own price lines are on.
- The "On trade goods" choice "Not ones my professions use" is gone, since it could leave an ingredient with no icon at all. If you had it, you now have "Not ones I keep for my recipes".

## Upgrades

- Wearing a quest prop or holiday clothes with no stats no longer hides the upgrade arrow on the real gear you took off for it.
- With two gear sets made of the same pieces, the one for the spec (or talent tree) you are playing is the one compared against.
- In Daylight UI's bags, Pawn's arrow no longer shows on a piece Caerdon Wardrobe has judged to be no upgrade. Switch off "Show the upgrade arrow" and Pawn's shows again.

## WoW Forever

- **Waylaid Crates** get the quest icon, and a star once you have everything to fill one. The goods kept for a crate get the quest icon too, and the tooltips list what each crate needs and what you already have. While the faction the crates are handed in to is set to Inactive, neither the crates nor their goods get the quest icon. *Settings:* Icons page, quest block, "Waylaid Crates, and the goods that fill them" (on).
- **A weapon to train your weapon skill with:** the best weapon of a skill you have not maxed and are not wearing is marked with crossed swords instead of the sell icon. *Settings:* Icons page, "Such a weapon:" (mark it, keep it with no icon, or judge it like any other weapon) and "Say in its tooltip which skill it is kept for".
- **Bags for the bank's bag slots:** a spare bag that would fill an empty bank bag slot, or replace a smaller bag there, gets the star instead of the sell icon. A bag kept for a slot you have yet to buy has no icon. *Settings:* "Bags that fill or improve one of my bag slots" and, in the Sellable block, "Bags no bigger than the ones I have equipped".
- Toons are shown and saved by both their names. Your existing records carry over the first time you log in to each toon.

## Daylight UI

- The sell and mail lists hang beside Daylight UI's vendor and mailbox windows and take on its look. The look is switched with Daylight UI's skins for other addons.
- The auction icon shows on the "From your bags" list of the Auction House's Sell tab.
- With your own layout in Daylight UI's bags, the icon is no longer covered by the slot borders' corners.
- Upgrade and set bonus lines show properly in Daylight UI's tooltips, with their icon and arrow.

## Other

- Tooltip lines about your other toons are now one row per toon: who, and one fact such as their rank or level. *Settings:* mail icon's block, "Name the toons something is for in its tooltip" (on) and "Also the toons that already have a copy" (off).
- Ready for Retail 12.1.7.

# What was new in v6.2.0

Caerdon Wardrobe now works with GudaBags.

## GudaBags

- **Icons in GudaBags' bags and bank:** the status icon, the binding text and the item level gain on every slot, placed by your layout at any slot size you set in GudaBags.
- **One mark for one thing.** Where Caerdon Wardrobe shows its own upgrade arrow, quest icon, binding text or gear set on a slot, GudaBags' mark for the same is hidden there: its upgrade arrow (Pawn's), its quest marks, its BoE and BoA labels and its equipment set mark. Switch one of those off in Caerdon Wardrobe's settings and GudaBags' own shows again. The layout editor (`/caerdonlayout`) has a note that says so while GudaBags is loaded.
- GudaBags' other marks stay as they are: its junk coin, item level, borders, charges, lock and the rest.
- Its guild bank and its view of another character's bags have no Caerdon Wardrobe icons.

# What was new in v6.1.0

Daylight UI's windows on WoW Forever have their icons, and two fixes for both games.

## Daylight UI (WoW Forever)

- **Icons in Daylight UI's own windows:** the vendor, the auction house, the mailbox, a quest's items at the NPC and in the quest journal, loot roll cards, and the profession window's recipe list and picked recipe.
- **One upgrade arrow in a bag slot.** Where Caerdon Wardrobe shows its arrow, Pawn's is no longer drawn beside it.
- **Your layout in Daylight UI's bags and bank, if you want it.** Daylight UI puts the icon in a slot's top right corner at a size of its own. The layout editor (`/caerdonlayout`) has a box, "Use my layout in Daylight UI's bags and bank", that puts it where your layout does. Daylight UI has marks of its own in a slot's corners, which the icon can then lie across.
- **The upgrade line of a comparison tooltip is one of Daylight UI's "If you swap" chips.** On Daylight UI's own tooltip cards, what a piece would gain you over the one you are wearing ("+30% Main") stands with the stat changes, green for an upgrade and red for a loss. A line that says more than that (both hands, PvP gear, another spec, a later level) stays a line.
- A slot that empties no longer keeps the item level gain of the item that left it, and the bags' icons follow what you learn, equip or change in the settings without being filled again.
- The bank no longer opens without its icons when the bags were opened before it.

## Fixes

- **WoW Forever, auction house:** a listing with a random suffix ("of the Bear") is compared with its suffix's stats, so it can show as the upgrade it is.
- **Thrown weapons** are no longer marked as a look to collect for another toon. The wardrobe has no place for them.

# What was new in v6.0.1

Fixes for the loot window, and for the sell, auction and mail icons on a hunter's pet food on WoW Forever.

- **Loot window:** every row has its icon again. Since v6.0.0 a quest item showed none there, and a piece of gear got its star only after a pause.
- **WoW Forever, hunters:** more of the food your pet eats is marked as safe to sell or auction. With plenty of its best food in your bags, the other kinds it eats get the icon; a second kind is left unmarked only while the best one is down to its last few pieces.
- **WoW Forever, hunters:** food that another of your toons' recipes take keeps its mail icon in your bags, as it has in the bank. Only your pet's best food is left without it.

# What was new in v6.0.0

A big update for both World of Warcraft (Retail) and WoW Forever. The icons are right in more places, and there are several new things to see in your bags.

## Upgrades

- **The arrow knows your loadouts.** A piece is compared with what you are wearing, with each gear set you have saved and with your other specs. A yellow arrow is an upgrade for what you are wearing on your spec's Pawn scale, a green one is a higher item level alone, and a red one is an upgrade for gear you are not wearing or for another spec.
- **The tooltip says what an upgrade is for, and by how much.**
- **Set bonuses.** The tooltip tells you when wearing a piece would gain or lose a tier set bonus, so an arrow never quietly costs you one.
- **Weapons are compared by the hands they take:** a two-hander against both pieces it would replace, a one-hander together with the best partner in your bags.
- **Gear sets can have a Pawn scale of their own,** and a set can be marked as PvP gear so that it is compared at PvP item levels. A set you named after one of your specs (or talent trees on WoW Forever) is matched to it by its name.
- **An upgrade you cannot wear yet** shows the grey gear in place of the arrow, and its tooltip says at which level it becomes one.
- **WoW Forever has upgrades too.** There are no specs there, so the talent tree with the most points decides which Pawn scale is yours.
- Where Pawn and Caerdon Wardrobe would say different things in a tooltip, you see one answer. An option brings Pawn's own notes back.

Everything above is set in the Upgrade block of the Icons page.

## Gear worth keeping for its next look (Retail)

- A piece whose look you already have is no longer marked for sale when it would get a look you are missing by being upgraded on its track or converted at the Catalyst. It gets a small mark that says which of the two to do.

## Quests

- **The quest icon goes away when the quest is behind you.** A quest item you have no more use for is marked as safe to sell.
- **Items for quests you have not picked up yet** now work with AllTheThings as well as QuestieDB, which brings them to Retail. You choose how far ahead to look and whether gray quests count. Gray quests are left out unless you switch them on (Icons page, "Also quests that have turned gray for this character"): at the level cap that is most older quests, so their items show no quest icon until you do.
- **An item that starts a quest** you have not taken gets the star with a small quest mark: use it.
- **Something a quest needs is never marked as a look to learn.** The quest icon comes first, so you do not sell or mail away what you have to hand in.
- A quest item you can read keeps its quest icon, with a small mark for the reading.
- The quest icon shows on auction house listings, with its own switch.
- The quest icon's setting is now followed in Sorted's bags and in the world quest list addons.

## Your other toons

- **A new mail icon** marks what this toon has no use for and another of your toons does: a recipe it can learn, an ingredient its recipes take, or a spell book or rune for its class. The tooltip names the toon.
- The mail icon stays away when that toon already has a copy in its bags, bank or mailbox, and from ingredients that vendors sell everywhere. Once you have bought or picked up one for every toon that wants it, the icon leaves the other copies too.
- **Spell books and runes** that teach this toon a spell it does not know get the star, or the grey gear until it has the level.
- **Ingredients your recipes have outgrown** are marked as safe to sell. Open each profession window once so the addon can note your recipes.

## Safe to sell

- WoW Forever: gear with classic stats such as spell power or attack power is no longer held back from the sell icon once you have its look.
- A piece you cannot wear yet is no longer kept just because its item level matches what you have on.
- WoW Forever: a hunter's food is kept by what the pet actually eats.

## Other addons

- **Skillet:** its recipe list shows the icon of what each recipe makes, as the game's own profession window does.
- **World Quest Tab** (Retail) is supported again: reward icons in its list and on its map pins.
- **Angrier World Quests:** the item level gain is no longer drawn over the reward's icon.

## Fixes

- A locked lockbox is shown as locked, not as something to open.
- An item taken from the mail, a vendor or a loot window gets its bag icon right away.
- Icons in BaudBag and Inventorian update after you learn a look or swap gear.
- BetterBags: every button is drawn when two of them show the same item.
- The combine icon is there after logging in, not only after a reload.
- A crafted piece you can still recraft is no longer marked for sale now and then.
- Housing: an item that teaches something you already know no longer gets a star.
- Changing spec or loot spec updates the icons.
- A recipe item is matched to its recipe where the two are worded differently.
- An ensemble's tooltip no longer has an empty row where the "Already known" line was hidden.
- WoW Forever: what the addon remembers about your toons is kept again now that the client no longer gives a realm name.
- A problem with one item or one supported addon no longer stops the icons everywhere else.

## Tidied up

- The tooltip switches sit with the icon they belong to on the Icons page.
- A change in the settings applies as soon as you click it.

Something looks wrong? Type `/cdebug`, point the debug frame at the item, press **Copy Details** and paste the result into an issue at https://github.com/Caerdon/CaerdonWardrobe/issues. Thank you!
