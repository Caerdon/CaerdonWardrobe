-- Reads what the test addon (CaerdonWardrobe_Tests) saved in each client and prints it.
--
--   luajit tools/test-results.lua [--wow DIR] [--file PATH] [section ...]
--
-- The client writes the file on /reload and on logout, so reload before reading. DIR is the
-- folder that holds _retail_ and _forever_; it defaults to $CAERDON_WOW, then to the usual
-- install folders. --file reads one saved variables file instead.
--
-- Sections (all of them when none is named): sessions, contracts, verdicts, snapshot,
-- timing, counters, journal, probes, questsources, questoffers, sources, search, teaches, traces, sightings, cache, integrations, rotation, transfers, errors. "detail" adds
-- every contract's stored detail, and
-- "contract:<id>" prints one contract in full.
--
-- This prints what the clients recorded. Whatever is listed here was seen in a client; what
-- is missing was not run there.

local SavedVars = dofile(((arg[0] or ""):gsub("\\", "/"):match("^(.*)/[^/]*$") or ".") .. "/savedvars.lua")

local wowDir = os.getenv("CAERDON_WOW")
local files, sections = {}, {}

do
    local i = 1
    while arg[i] do
        if arg[i] == "--wow" then
            wowDir = arg[i + 1]
            i = i + 1
        elseif arg[i] == "--file" then
            files[#files + 1] = { path = arg[i + 1], label = arg[i + 1] }
            i = i + 1
        elseif arg[i]:sub(1, 2) == "--" then
            io.stderr:write("usage: luajit tools/test-results.lua [--wow DIR] [--file PATH] [section ...]\n")
            os.exit(2)
        else
            sections[arg[i]] = true
        end
        i = i + 1
    end
end

-- "contract:<id>" names single contracts rather than a section.
local namedSection, singleContracts = false, false
for name in pairs(sections) do
    if name:find("^contract:") then singleContracts = true else namedSection = true end
end

local function wants(section)
    if section == "contracts" and singleContracts then return true end
    return (not namedSection and not singleContracts) or sections[section] or false
end

local function exists(path)
    local handle = io.open(path, "rb")
    if handle then handle:close() end
    return handle ~= nil
end

local function listDirs(path)
    local windows = package.config:sub(1, 1) == "\\"
    local command = windows and ('dir /b /ad "%s" 2>NUL'):format(path:gsub("/", "\\"))
        or ('ls -1 "%s" 2>/dev/null'):format(path)
    local names = {}
    local pipe = io.popen(command)
    if pipe then
        for line in pipe:lines() do names[#names + 1] = (line:gsub("\r$", "")) end
        pipe:close()
    end
    return names
end

if #files == 0 then
    local candidates = { wowDir, "C:/Program Files (x86)/World of Warcraft", "C:/Program Files/World of Warcraft",
        "/Applications/World of Warcraft" }
    for index = 1, 4 do
        local dir = candidates[index]
        if dir and (exists(dir .. "/_retail_/Wow.exe") or #listDirs(dir .. "/_retail_/WTF/Account") > 0
            or #listDirs(dir .. "/_forever_/WTF/Account") > 0) then
            wowDir = dir:gsub("\\", "/")
            break
        end
    end
    if not wowDir then
        io.stderr:write("test-results: no World of Warcraft folder found; pass --wow DIR or set CAERDON_WOW\n")
        os.exit(2)
    end
    for _, flavor in ipairs({ "_retail_", "_forever_" }) do
        local accounts = wowDir .. "/" .. flavor .. "/WTF/Account"
        for _, account in ipairs(listDirs(accounts)) do
            local path = accounts .. "/" .. account .. "/SavedVariables/CaerdonWardrobe_Tests.lua"
            if exists(path) then
                files[#files + 1] = { path = path, label = flavor .. " account " .. account }
            end
        end
    end
    if #files == 0 then
        print("No results yet under " .. wowDir .. ": enable Caerdon Wardrobe Tests, log in, then /reload.")
        os.exit(0)
    end
end

------------------------------------------------------------------------------------------

local function sortedKeys(map)
    local keys = {}
    for key in pairs(map or {}) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        if type(a) == type(b) then return a < b end
        return tostring(a) < tostring(b)
    end)
    return keys
end

local function when(stamp)
    return stamp and os.date("%Y-%m-%d %H:%M", stamp) or "?"
end

local function inline(value, depth)
    depth = depth or 0
    if type(value) ~= "table" then
        return tostring(value)
    end
    local parts, isList = {}, #value > 0
    for _, key in ipairs(sortedKeys(value)) do
        local text = depth < 3 and inline(value[key], depth + 1) or "..."
        parts[#parts + 1] = isList and type(key) == "number" and text or (tostring(key) .. "=" .. text)
    end
    return "{" .. table.concat(parts, ", ") .. "}"
end

local function block(value, indent)
    for _, key in ipairs(sortedKeys(value)) do
        local item = value[key]
        if type(item) == "table" and next(item) ~= nil and #inline(item) > 100 then
            print(indent .. tostring(key) .. ":")
            block(item, indent .. "  ")
        else
            print(indent .. tostring(key) .. ": " .. inline(item))
        end
    end
end

local function plainText(text)
    return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"))
end

local function figure(value)
    if type(value) == "number" and value ~= math.floor(value) then
        return (("%.3f"):format(value):gsub("0+$", ""):gsub("%.$", ""))
    end
    return value == nil and "-" or tostring(value)
end

local function share(profiler, name)
    local value = profiler and profiler.share and profiler.share[name]
    return value and ("%.2f%%"):format(value * 100) or "-"
end

------------------------------------------------------------------------------------------

local function printSessions(db)
    print("  Sessions (newest last):")
    for _, session in ipairs(db.sessions or {}) do
        print(("    %s  %s %s  %s (%s)  addon %s"):format(when(session.at), tostring(session.flavor),
            tostring(session.build), tostring(session.toon), tostring(session.signature),
            tostring(session.subjectVersion)))
        -- What the session's full refreshes were, written as it ended (a session that has not
        -- ended, or one from before this was stored, has none).
        local refreshes = session.refreshes
        if refreshes and session.minutes then
            local minutes = math.max(session.minutes, 0.01)
            local forced, parts = 0, {}
            for _, name in ipairs(sortedKeys(refreshes.by or {})) do
                if tostring(name):find("^CaerdonWardrobe_Tests/") then
                    forced = forced + refreshes.by[name]
                else
                    parts[#parts + 1] = ("%s %d"):format(tostring(name), refreshes.by[name])
                end
            end
            local own = (refreshes.total or 0) - forced
            print(("        %.1f minutes, %d full refreshes of the addon's own (%.2f a minute)%s%s"):format(session.minutes,
                own, own / minutes, forced > 0 and (", %d more forced by the tests"):format(forced) or "",
                #parts > 0 and (": " .. table.concat(parts, ", ")) or ""))
            -- How often the windows drew for them: refreshes in a run share one redraw. A redraw
            -- is the tests' when the newest refresh before it was (a record from before redraws
            -- were counted has none).
            local redraws = refreshes.redraws
            if redraws then
                local forcedRedraws = 0
                for name, count in pairs(redraws.by or {}) do
                    if tostring(name):find("^CaerdonWardrobe_Tests/") then
                        forcedRedraws = forcedRedraws + count
                    end
                end
                local ownRedraws = (redraws.total or 0) - forcedRedraws
                print(("        the windows drew again %d times for them (%.2f a minute)%s"):format(ownRedraws, ownRedraws / minutes,
                    forcedRedraws > 0 and (", %d more times for the tests"):format(forcedRedraws) or ""))
            end
            -- The refreshes that said what had changed and kept the rest (the tests' forced
            -- ones included; a record from before a refresh could say so has none).
            parts = {}
            for _, name in ipairs(sortedKeys(refreshes.about or {})) do
                parts[#parts + 1] = ("%s %d"):format(tostring(name), refreshes.about[name])
            end
            if #parts > 0 then
                print("        of all refreshes, about one thing only: " .. table.concat(parts, ", "))
            end
            for _, watch in ipairs(refreshes.watched or {}) do
                print(("        watched %s: %s events, read %s times, %s changes%s"):format(tostring(watch.name),
                    figure(watch.events), figure(watch.checks), figure(watch.changes),
                    watch.notRegistered and ("; this client has no " .. tostring(watch.notRegistered)) or ""))
            end
            for _, entry in ipairs(refreshes.recent or {}) do
                if entry.detail then
                    print(("        at %s s: %s (%s)%s"):format(figure(entry.at), tostring(entry.trigger), tostring(entry.detail),
                        entry.about and (", about " .. tostring(entry.about)) or ""))
                end
            end
            if session.counts then
                print("        events: " .. inline(session.counts))
            end
        end
    end
end

local function printContracts(db, withDetail)
    for _, build in ipairs(sortedKeys(db.contracts)) do
        print("  Contracts, build " .. build .. ":")
        local results = db.contracts[build]
        for _, id in ipairs(sortedKeys(results)) do
            local result = results[id]
            local listed = sections.contracts or sections.detail or not singleContracts or sections["contract:" .. id]
            if listed then
            -- A reload writes this file before it can prove itself: the file then holds the
            -- request, and the result only arrives with the next reload or logout.
            local pending = db.pending and db.pending.reload
            local message = result.message and plainText(result.message) or ""
            local final = result.status == "pass" or result.status == "fail" or result.status == "info"
            if pending and not final and id == "reload." .. tostring(pending.how) then
                message = ("asked for at %s, and this file was written by that reload; the result comes with the next save")
                    :format(when(pending.at))
            end
            print(("    %-7s %-34s %s%s"):format(tostring(result.status), id,
                message, result.toon and ("  [" .. result.toon .. "]") or ""))
            if result.failures and #result.failures > 1 then
                for index = 2, #result.failures do print("            also: " .. plainText(result.failures[index])) end
            end
            if (withDetail or sections["contract:" .. id]) and result.detail then
                block(result.detail, "            ")
            end
            end
        end
        local events = db.events and db.events[build]
        if events and events.minutes and (sections.contracts or not singleContracts) then
            print(("  Events over %.0f minutes of play, build %s (per minute):"):format(events.minutes, build))
            for _, name in ipairs(sortedKeys(events.counts)) do
                print(("    %-36s %6d  %.2f"):format(name, events.counts[name], events.counts[name] / math.max(events.minutes, 0.01)))
            end
            -- The core's own count of what caused each RefreshItems. It starts with the first
            -- session that had counters, so its sum can be below the RefreshItems line above.
            if events.triggers then
                print("    RefreshItems by what caused it (an event, or the line that asked):")
                for _, name in ipairs(sortedKeys(events.triggers)) do
                    print(("      %-48s %6d  %.2f"):format(name, events.triggers[name], events.triggers[name] / math.max(events.minutes, 0.01)))
                end
            end
        end
    end
end

local function printVerdicts(db)
    print("  Verdict tests (a kind of toon nobody has run is not listed):")
    for _, id in ipairs(sortedKeys(db.verdicts)) do
        for _, kind in ipairs(sortedKeys(db.verdicts[id])) do
            local record = db.verdicts[id][kind]
            print(("    %-10s %s [%s]  on %s, %s, %s%s"):format(tostring(record.state), id, kind, tostring(record.toon),
                tostring(record.build), when(record.at),
                record.confirmed and "" or "  (expectation not confirmed in game)"))
            for _, itemID in ipairs(sortedKeys(record.cases)) do
                local case = record.cases[itemID]
                print(("        item %-7s %-10s %s%s"):format(tostring(itemID), tostring(case.result),
                    case.status and ("status " .. tostring(case.status)) or "", case.note and ("  " .. case.note) or ""))
            end
        end
    end
end

-- The items of a snapshot that were never drawn, with how far each got.
local function printNeverDrawn(snapshot)
    for _, entry in ipairs(snapshot.entries) do
        if entry.note then
            print(("        never drawn: %s (item %s, container %s slot %s)%s"):format(plainText(entry.link), tostring(entry.itemID),
                tostring(entry.bag), tostring(entry.slot), entry.stuck and (": " .. inline(entry.stuck)) or ""))
        end
    end
end

local function printSnapshots(db)
    for _, toon in ipairs(sortedKeys(db.snapshots)) do
        local store = db.snapshots[toon]
        print("  Snapshot, " .. toon .. ":")
        if store.base then
            print(("    base   %s  %d items%s, bank %s, addon %s, build %s"):format(when(store.base.at),
                #store.base.entries, (store.base.notDrawn or 0) > 0 and (", %d never drawn"):format(store.base.notDrawn) or "",
                store.base.bank and "included" or "not open", tostring(store.base.subjectVersion), tostring(store.base.build)))
            printNeverDrawn(store.base)
        end
        if store.last then
            print(("    latest %s  %d items%s, bank %s"):format(when(store.last.at), #store.last.entries,
                (store.last.notDrawn or 0) > 0 and (", %d never drawn"):format(store.last.notDrawn) or "",
                store.last.bank and "included" or "not open"))
            printNeverDrawn(store.last)
        end
        local diff = store.diff
        if diff then
            print(("    diff: %d the same, %d changed, %d only in the base, %d only in the latest (containers %s)"):format(
                diff.same, #diff.changed, #diff.onlyInBase, #diff.onlyInAfter, inline(diff.containersCompared)))
            for _, change in ipairs(diff.changed) do
                print("      " .. plainText(change.link) .. ": " .. tostring(change.summary))
                if change.why then print("          binding result: " .. inline(change.why)) end
                if change.transmog then print("          transmog info:  " .. inline(change.transmog)) end
            end
            if #diff.settingsChanged > 0 then
                print("    the addon's settings differ from the base:")
                for _, line in ipairs(diff.settingsChanged) do print("      " .. line) end
            end
            if not diff.addonsChanged then
                print("    which other addons the base was taken with is not on record")
            elseif #diff.addonsChanged > 0 then
                print("    other addons differ from the base, so a change above may not be the addon's:")
                for _, line in ipairs(diff.addonsChanged) do print("      " .. line) end
            end
            for _, entry in ipairs(diff.onlyInBase) do print("      only in the base: " .. plainText(entry)) end
            for _, entry in ipairs(diff.onlyInAfter) do print("      only in the latest: " .. plainText(entry)) end
        elseif store.base then
            print("    nothing compared yet: /cwtest snapshot after the change")
        end

        -- What every session recorded by itself, each against the session before it.
        local auto = store.auto
        if auto then
            for _, part in ipairs({ "bags", "bank" }) do
                local latest = auto[part]
                if latest then
                    print(("    by itself, %s: last recorded %s, %d items%s"):format(part, when(latest.at), #latest.entries,
                        (latest.notDrawn or 0) > 0 and (", %d never drawn"):format(latest.notDrawn) or ""))
                    printNeverDrawn(latest)
                end
            end
            for _, entry in ipairs(auto.history or {}) do
                local changed = entry.changedCount or #entry.changed
                print(("      %s %s against %s: %d the same, %d changed, %d gone, %d new%s%s"):format(tostring(entry.part),
                    when(entry.after.at), when(entry.base.at), entry.same, changed, #entry.onlyInBase, #entry.onlyInAfter,
                    #entry.settingsChanged > 0 and (", %d settings differ"):format(#entry.settingsChanged) or "",
                    not entry.addonsChanged and ", other addons unknown"
                        or #entry.addonsChanged > 0 and (", %d other addons differ"):format(#entry.addonsChanged) or ""))
                for _, change in ipairs(entry.changed) do
                    print("          " .. plainText(change.link) .. ": " .. tostring(change.summary))
                    if change.why then print("              binding result: " .. inline(change.why)) end
                    if change.transmog then print("              transmog info:  " .. inline(change.transmog)) end
                end
                if changed > #entry.changed then
                    print(("          and %d more"):format(changed - #entry.changed))
                end
                -- What else differs is only worth reading when something changed.
                if changed > 0 then
                    for _, line in ipairs(entry.settingsChanged) do print("          setting: " .. line) end
                    for _, line in ipairs(entry.addonsChanged or {}) do print("          addon: " .. line) end
                end
            end
        end
    end
end

-- What differs between two recorded sets of other addons, as lines; nil when one is unknown.
local function addonChanges(db, beforeKey, afterKey)
    local sets = db.addonSets or {}
    local before = beforeKey and sets[beforeKey] and sets[beforeKey].addons
    local after = afterKey and sets[afterKey] and sets[afterKey].addons
    if not before or not after then
        return nil
    end
    local lines = {}
    for _, name in ipairs(sortedKeys(before)) do
        if after[name] == nil then
            lines[#lines + 1] = name .. " " .. before[name] .. " was removed"
        elseif after[name] ~= before[name] then
            lines[#lines + 1] = name .. " " .. before[name] .. " -> " .. after[name]
        end
    end
    for _, name in ipairs(sortedKeys(after)) do
        if before[name] == nil then
            lines[#lines + 1] = name .. " " .. after[name] .. " was added"
        end
    end
    return lines
end

-- Says so when a record was taken with other addons than the one before it: the two are
-- then not a before and after of the addon alone.
local function printAddonChange(db, previous, record)
    if not previous or previous.addons == record.addons then
        return
    end
    local lines = addonChanges(db, previous.addons, record.addons)
    if not lines then
        print("      (which other addons were enabled is not on record for the next entry or the one above)")
    elseif #lines > 0 then
        print("      (other addons changed between the entry above and the next: " .. table.concat(lines, "; ") .. ")")
    end
end

-- The events that came during one timed refresh, with the items an item-data event named.
local function describeEvents(run)
    local events = {}
    for _, name in ipairs(sortedKeys(run.events or {})) do
        local entry = run.events[name]
        local text = ("%s x%d from %s ms"):format(name, entry.count, figure(entry.firstMs))
        if entry.items then
            local items = {}
            for _, item in ipairs(entry.items) do
                items[#items + 1] = tostring(item.id) .. (item.ok == true and "" or (" (" .. tostring(item.ok) .. ")"))
            end
            text = text .. " [items " .. table.concat(items, ", ") .. "]"
        end
        events[#events + 1] = text
    end
    return events
end

-- One window's part of a timed refresh: its draws, and what was more or less than a draw
-- (requests that were not drawn, requests for an empty slot, draws on a button nobody saw).
-- A record from before these were counted has the draws only.
local function describeFeature(name, entry, withTimes)
    local text = ("%s %d"):format(name, entry.draws or 0)
    if withTimes and entry.firstMs then
        text = text .. (" (%s-%s ms)"):format(figure(entry.firstMs), figure(entry.lastMs))
    end
    local notes = {}
    if entry.requests and entry.requests ~= entry.draws then
        notes[#notes + 1] = ("%d requests%s"):format(entry.requests,
            (entry.empty or 0) > 0 and (", %d of them for an empty slot"):format(entry.empty) or "")
    end
    if (entry.unseen or 0) > 0 then
        notes[#notes + 1] = ("%d not on screen"):format(entry.unseen)
    end
    if #notes > 0 then
        text = text .. " [" .. table.concat(notes, "; ") .. "]"
    end
    return text
end

-- The queue works by the frame, so the icon times of a refresh depend on the frame rate it
-- ran at. Names the runs that had a much lower one than the best of the record (a client in
-- the background runs at 30 frames a second). nil for a record without run lengths.
local function describeFrameRates(runs)
    local rates, best = {}, nil
    for index, run in ipairs(runs) do
        if run.frames and run.seconds and run.seconds > 0 then
            rates[index] = run.frames / run.seconds
            best = math.max(best or rates[index], rates[index])
        end
    end
    if not best then
        return nil
    end
    local slow, slowest = 0, nil
    for _, rate in pairs(rates) do
        if rate < best * 0.6 then
            slow = slow + 1
            slowest = math.min(slowest or rate, rate)
        end
    end
    if slow == 0 then
        return nil
    end
    return ("%d of %d refreshes ran at %d frames a second or little more, the best at %d: icon times are not comparable across them")
        :format(slow, #runs, math.floor(slowest + 0.5), math.floor(best + 0.5))
end

-- Refused items as "216679 x4 at 12.3 s": how often the client said no, and when first.
local function describeRefused(items)
    local parts = {}
    for _, item in ipairs(items or {}) do
        local times = (item.info or 0) + (item.load or 0)
        parts[#parts + 1] = ("%s x%d at %s s%s"):format(tostring(item.id), times, figure(item.first),
            (item.duringTests or 0) > 0 and (" (+%d while a test was asking)"):format(item.duringTests) or "")
    end
    return parts
end

-- The core's profile: one line per function, then the queue.
local function printProfile(profile, indent, perRun)
    if type(profile) ~= "table" then
        return
    end
    local divide = perRun and perRun > 0 and perRun or 1
    local unit = divide > 1 and " per refresh" or ""
    print(indent .. ("function: calls%s, ms%s (own: without the listed functions it calls), ms per call, worst call, KB%s (own)")
        :format(unit, unit, unit))
    for _, entry in ipairs(profile.functions or {}) do
        if (entry.calls or 0) > 0 then
            print(indent .. ("  %-36s %7s  %9s (own %9s)  %7s each  worst %7s  %9s KB (own %9s)%s%s"):format(tostring(entry.label),
                figure(entry.calls / divide), figure(entry.ms / divide), figure(entry.ownMs / divide),
                figure(entry.ms / entry.calls), figure(entry.worstMs), figure(entry.kb / divide), figure(entry.ownKB / divide),
                entry.worstItem and ("  worst on item " .. tostring(entry.worstItem)) or "",
                (entry.collected or 0) > 0 and ("  collector ran in " .. tostring(entry.collected)) or ""))
        end
    end
    for _, name in ipairs(profile.missing or {}) do
        print(indent .. "  NOT FOUND, so not counted: " .. tostring(name))
    end
    local wait = profile.queueWait
    if wait then
        print(indent .. ("wait in the queue: %s draws, mean %s ms, longest %s ms"):format(figure(wait.count), figure(wait.meanMs), figure(wait.worstMs)))
    end
    local drains = profile.drains
    if drains then
        print(indent .. ("drains of the queue: %s, %s passes, %s ms, longest pass %s ms, %s KB"):format(figure(drains.count),
            figure(drains.passes), figure(drains.ms), figure(drains.worstPassMs), figure(drains.kb)))
        for _, done in ipairs(drains.recent or {}) do
            print(indent .. ("  at %s s: %s draws in %s s, %s passes, %s ms, longest pass %s ms, %s KB%s"):format(figure(done.at),
                figure(done.draws), figure(done.seconds), figure(done.passes), figure(done.ms), figure(done.worstPassMs),
                figure(done.kb), (done.collected or 0) > 0 and ("  collector ran in " .. tostring(done.collected) .. " passes") or ""))
        end
    end
end

-- The core's ledger: milestones, what the client was asked to load, refreshes by trigger.
local function printLedger(ledger, indent)
    if type(ledger) ~= "table" then
        return
    end
    local parts = {}
    for _, milestone in ipairs(ledger.milestones or {}) do
        parts[#parts + 1] = ("%s %s"):format(tostring(milestone.name), figure(milestone.seconds))
    end
    print(indent .. "from the addon's first line (s): " .. (#parts > 0 and table.concat(parts, ", ") or "no milestone")
        .. ("; read at %s"):format(figure(ledger.secondsSinceLoad)))
    -- What each feature's Init cost at login (records from before it was taken have none).
    local starts = ledger.starts
    if type(starts) == "table" and type(starts.features) == "table" then
        parts = {}
        for index = 1, math.min(#starts.features, 8) do
            local start = starts.features[index]
            parts[#parts + 1] = ("%s %s ms%s"):format(tostring(start.name), figure(start.ms),
                start.kb and (" " .. figure(start.kb) .. " KB") or "")
        end
        print(indent .. ("features started: %s in %s ms, %s KB; the dearest: %s"):format(figure(starts.count),
            figure(starts.ms), figure(starts.kb), table.concat(parts, ", ")))
    end
    local refreshes = ledger.refreshes
    if refreshes then
        parts = {}
        for _, name in ipairs(sortedKeys(refreshes.by)) do
            parts[#parts + 1] = ("%s %d"):format(tostring(name), refreshes.by[name])
        end
        print(indent .. ("full refreshes: %s%s"):format(figure(refreshes.total), #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or ""))
        if refreshes.redraws then
            print(indent .. ("  the windows drew again %s times"):format(figure(refreshes.redraws.total)))
        end
        parts = {}
        for _, name in ipairs(sortedKeys(refreshes.about or {})) do
            parts[#parts + 1] = ("%s %d"):format(tostring(name), refreshes.about[name])
        end
        if #parts > 0 then
            print(indent .. "  of them about one thing only: " .. table.concat(parts, ", "))
        end
        -- The watcher: events that came against the changes it found (records from before it have none).
        for _, watch in ipairs(refreshes.watched or {}) do
            print(indent .. ("  watched %s: %s events, read %s times, %s changes%s"):format(tostring(watch.name),
                figure(watch.events), figure(watch.checks), figure(watch.changes),
                watch.notRegistered and ("; this client has no " .. tostring(watch.notRegistered)) or ""))
        end
        -- What a refresh's caller said had changed, for the ones that said.
        for _, entry in ipairs(refreshes.recent or {}) do
            if entry.detail then
                print(indent .. ("  at %s s: %s (%s)%s"):format(figure(entry.at), tostring(entry.trigger), tostring(entry.detail),
                    entry.about and (", about " .. tostring(entry.about)) or ""))
            end
        end
    end
    local loads = ledger.itemLoads
    if loads then
        print(indent .. ("loads asked of the client: %s (%s loaded, %s failed, %s not answered), mean answer %s s, slowest %s s"):format(
            figure(loads.asked), figure(loads.loaded), figure(loads.failed), #(loads.unanswered or {}),
            figure(loads.meanSeconds), figure(loads.slowestSeconds)))
        for _, by in ipairs(sortedKeys(loads.by)) do
            local entry = loads.by[by]
            print(indent .. ("  asked by %s: %s, failed %s"):format(tostring(by), figure(entry.asked), figure(entry.failed)))
        end
        for _, failure in ipairs(loads.failures or {}) do
            print(indent .. ("  FAILED: %s %s x%s, first asked at %s s (%s) by %s, answered after %s s"):format(tostring(failure.kind),
                tostring(failure.id), figure(failure.times), figure(failure.at), tostring(failure.phase),
                tostring(failure.where or failure.by), figure(failure.after)))
        end
        for _, request in ipairs(loads.unanswered or {}) do
            print(indent .. ("  not answered: %s %s, asked at %s s (%s) by %s, %s s before the reading"):format(tostring(request.kind),
                tostring(request.id), figure(request.at), tostring(request.phase), tostring(request.where or request.by),
                figure(request.waiting)))
        end
    end
end

local function printCounters(db)
    if #(db.counters or {}) == 0 then
        return
    end
    print("  The core's counters, as stored by /cwtest counters (newest last):")
    for _, record in ipairs(db.counters) do
        print(("    %s  [%s, %s, addon %s]"):format(when(record.at), tostring(record.toon), tostring(record.build),
            tostring(record.subjectVersion)))
        local report = record.report or {}
        printLedger(report, "      ")
        local profile = report.profile
        if profile and profile.attached then
            print(("      profile %s, figures since %s s:"):format(profile.on and "on" or "off", figure(profile.since)))
            printProfile(profile, "        ")
        else
            print("      profile: never switched on")
        end
    end
end

local function printTiming(db)
    print("  Timing (addon time is the client profiler's, summed per frame):")
    local previous
    for _, record in ipairs(db.timing or {}) do
        printAddonChange(db, previous, record)
        previous = record
        if record.kind == "refresh" then
            print(("    %s  %-8s %-10s x%d  draws %s  addon ms median %s worst %s, longest frame %s  last icon ms %s  first icon ms %s  memory KB %s  [%s, %s, addon %s]")
                :format(when(record.at), "refresh",
                    record.changed and (tostring(record.label) .. " [about " .. tostring(record.changed) .. "]") or tostring(record.label),
                    #record.runs, figure(record.medianDraws),
                    figure(record.medianCpuMs), figure(record.worstCpuMs), figure(record.worstFrameMs),
                    figure(record.medianLastDrawMs),
                    figure(record.medianFirstDrawMs), figure(record.medianMemoryKB), tostring(record.toon),
                    tostring(record.build), tostring(record.subjectVersion)))
            local fewest, most = record.fewestDraws, record.mostDraws
            if not fewest then
                for _, run in ipairs(record.runs) do
                    fewest = math.min(fewest or run.draws, run.draws)
                    most = math.max(most or run.draws, run.draws)
                end
            end
            if fewest == most and record.runs[1] and record.runs[1].byFeature then
                local parts = {}
                for _, name in ipairs(sortedKeys(record.runs[1].byFeature)) do
                    parts[#parts + 1] = describeFeature(name, record.runs[1].byFeature[name])
                end
                local events = describeEvents(record.runs[1])
                print("        drawn per refresh: " .. table.concat(parts, ", ")
                    .. (#events > 0 and ("; events in the first: " .. table.concat(events, ", ")) or ""))
            end
            if fewest ~= most then
                -- A refresh the addon was asked for again, or items that waited for data, are
                -- its own doing (named per refresh below); with neither, something else drew.
                local unexplained = 0
                for _, run in ipairs(record.runs) do
                    if run.draws ~= record.medianDraws and not (run.refreshes and #run.refreshes > 1) and not (run.waits and next(run.waits)) then
                        unexplained = unexplained + 1
                    end
                end
                if unexplained > 0 then
                    print(("        NOT A CLEAN RUN: the refreshes drew between %d and %d items, %d of them with no cause the addon knows, so something else was drawing too")
                        :format(fewest, most, unexplained))
                else
                    print(("        the refreshes drew between %d and %d items, by the addon's own doing (the medians stand):")
                        :format(fewest, most))
                end
                -- Per refresh: which window drew how much and from when, and which events came.
                for index, run in ipairs(record.runs) do
                    local parts = {}
                    for _, name in ipairs(sortedKeys(run.byFeature or {})) do
                        parts[#parts + 1] = describeFeature(name, run.byFeature[name], true)
                    end
                    local events = describeEvents(run)
                    -- The refreshes that came during the run beside its own, by who asked.
                    local asked = {}
                    for which, entry in ipairs(run.refreshes or {}) do
                        if which > 1 then
                            asked[#asked + 1] = ("%s%s after %s ms"):format(tostring(entry.who),
                                entry.detail and (" (" .. tostring(entry.detail) .. ")") or "", tostring(entry.ms))
                        end
                    end
                    -- The draws that had waited for data, by what they waited for.
                    local waited = {}
                    for _, why in ipairs(sortedKeys(run.waits or {})) do
                        local entry = run.waits[why]
                        waited[#waited + 1] = ("%s for %s (%s ms at the longest)"):format(tostring(entry.count), tostring(why),
                            tostring(entry.longestMs))
                    end
                    print(("          %2d: %d draws%s%s%s%s%s"):format(index, run.draws,
                        #parts > 0 and (": " .. table.concat(parts, ", ")) or "",
                        #events > 0 and ("; events: " .. table.concat(events, ", ")) or "",
                        run.tooltip and ("; tooltip on " .. tostring(run.tooltip)) or "",
                        #asked > 0 and ("; REFRESHED AGAIN BY: " .. table.concat(asked, "; ")) or "",
                        #waited > 0 and ("; WAITED FOR DATA: " .. table.concat(waited, ", ")) or ""))
                end
            end
            local frameRates = describeFrameRates(record.runs)
            if frameRates then
                print("        FRAME RATE: " .. frameRates)
            end
            print(("        profiler after: recent %s ms (%s), peak %s ms, session %s ms (%s)%s"):format(
                figure(record.profilerAfter and record.profilerAfter.RecentAverageTime), share(record.profilerAfter, "RecentAverageTime"),
                figure(record.profilerAfter and record.profilerAfter.PeakTime),
                figure(record.profilerAfter and record.profilerAfter.SessionAverageTime), share(record.profilerAfter, "SessionAverageTime"),
                record.refreshItemsCalls ~= #record.runs and ("; " .. tostring(record.refreshItemsCalls) .. " refreshes happened during the " .. #record.runs .. " runs") or ""))
            local counted = record.counted
            if counted then
                print(("        counted, %s more refreshes with the core's profile on (addon ms median %s against %s without, draws %s):")
                    :format(figure(counted.runs), figure(counted.medianCpuMs), figure(record.medianCpuMs), figure(counted.medianDraws)))
                printProfile(counted.profile, "          ", counted.runs)
            end
        elseif record.kind == "open" then
            -- A refresh with the window closed, then the window opened by hand.
            local closed = record.closed or {}
            print(("    %s  %-8s %-10s closed: draws %s  addon ms %s  memory KB %s  [%s, %s, addon %s]")
                :format(when(record.at), "open", tostring(record.label), figure(closed.draws), figure(closed.cpuMs),
                    figure(closed.memoryKB), tostring(record.toon), tostring(record.build), tostring(record.subjectVersion)))
            if record.nothingAsked then
                print("        opened: nothing was asked for while the test waited")
            else
                local parts = {}
                for _, name in ipairs(sortedKeys(record.byFeature or {})) do
                    parts[#parts + 1] = describeFeature(name, record.byFeature[name], true)
                end
                print(("        opened: draws %s  addon ms %s, longest frame %s  first icon ms %s  last icon ms %s  (from the first request; %s frames in %s s)%s")
                    :format(figure(record.draws), figure(record.cpuMs), figure(record.worstFrameMs),
                        figure(record.firstDrawMs), figure(record.lastDrawMs), figure(record.frames), figure(record.seconds),
                        record.timedOut and "  TIMED OUT" or ""))
                if #parts > 0 then
                    print("        drawn on opening: " .. table.concat(parts, ", "))
                end
                if record.staleCount then
                    if record.staleCount == 0 then
                        print(("        all %s bag buttons on screen were drawn since the refresh"):format(figure(record.bagButtonsOnScreen)))
                    else
                        local where = {}
                        for _, entry in ipairs(record.stale or {}) do
                            where[#where + 1] = ("%s %s/%s"):format(tostring(entry.feature), tostring(entry.bag), tostring(entry.slot))
                        end
                        print(("        STALE: %s of %s bag buttons on screen were not drawn since the refresh: %s")
                            :format(figure(record.staleCount), figure(record.bagButtonsOnScreen), table.concat(where, ", ")))
                    end
                end
            end
        elseif record.kind == "idle" then
            print(("    %s  %-8s %ss  addon ms %s (%s per second, worst frame %s)  refreshes per minute %s  draws %s  memory KB %s  [%s, %s]")
                :format(when(record.at), "idle", figure(record.seconds), figure(record.cpuMs), figure(record.cpuMsPerSecond),
                    figure(record.worstFrameMs), figure(record.refreshItemsPerMinute), figure(record.draws),
                    figure(record.memoryKB), tostring(record.toon), tostring(record.build)))
            print("        events: " .. inline(record.counts))
            if record.refreshTriggers and next(record.refreshTriggers) then
                print("        refreshes by what caused them: " .. inline(record.refreshTriggers))
            end
        end
    end
    print("  Logins and reloads:")
    for _, record in ipairs(db.logins or {}) do
        print(("    %s  %-6s to world %ss, world to idle %ss%s  draws %s  refreshes %s  memory KB %s  profiler session %s ms (%s) peak %s ms  [%s, %s]")
            :format(when(record.at), tostring(record.label), figure(record.secondsFromLoadToWorld),
                figure(record.secondsFromWorldToIdle), record.drained and "" or " (never idle)", figure(record.draws),
                figure(record.refreshItemsCalls), figure(record.memoryKB),
                figure(record.profiler and record.profiler.SessionAverageTime), share(record.profiler, "SessionAverageTime"),
                figure(record.profiler and record.profiler.PeakTime), tostring(record.toon), tostring(record.build)))
        local refused = record.refusedItems
        if refused and refused.distinct > 0 then
            print(("        the client refused %d item%s by then (seconds after the tests' load; any addon may have asked): %s%s")
                :format(refused.distinct, refused.distinct == 1 and "" or "s", table.concat(describeRefused(refused.items), ", "),
                    refused.distinct > #refused.items and ", ..." or ""))
        end
        printLedger(record.core, "        ")
        if record.debugOn then
            print("        Enable debug was on during this login: it adds work to every draw")
        end
        if record.profile then
            print("        profiled from the tests' load (asked for with /cwtest counters login):")
            printProfile(record.profile, "          ")
        end
    end
end

local function printJournal(db)
    local journal = db.journal or {}
    print(("  Journal (%d entries, the last 25):"):format(#journal))
    for index = math.max(1, #journal - 24), #journal do
        local entry = journal[index]
        local what = entry.what or {}
        print(("    %s  %-42s %s  %s level %s  likely: %s"):format(when(entry.at), tostring(entry.event),
            tostring(what.name or what.itemID or what.sourceID or what.recipeID or what.mountID or what.level or ""),
            tostring(entry.toon), tostring(entry.level), tostring(entry.likely)))
        for _, around in ipairs(entry.around or {}) do
            local offset, kind = around.offset, around.kind
            around.offset, around.kind = nil, nil
            print(("        %+6.2fs %s %s"):format(offset or 0, tostring(kind), next(around) and inline(around) or ""))
            around.offset, around.kind = offset, kind
        end
    end
end

local function printProbes(db)
    for _, toon in ipairs(sortedKeys(db.probes)) do
        print("  Probes, " .. toon .. ":")
        for _, itemID in ipairs(sortedKeys(db.probes[toon])) do
            local probe = db.probes[toon][itemID]
            print(("    item %s %s: %s  (%s)"):format(tostring(itemID), plainText(probe.link or ""),
                probe.note or ("status " .. tostring(probe.status) .. (probe.binding and (", binding " .. tostring(probe.binding)) or "")),
                when(probe.at)))
            if probe.facts then print("        facts:    " .. inline(probe.facts)) end
            if probe.why then print("        binding:  " .. inline(probe.why)) end
            if probe.transmog then print("        transmog: " .. inline(probe.transmog)) end
            if probe.useSpell then print("        use spell: " .. inline(probe.useSpell)) end
            for index, line in ipairs(probe.tooltip or {}) do
                print(("        line %2d:  %s"):format(index, inline(line)))
            end
        end
    end
end

-- /cwtest quest: what the client, AllTheThings and the addon each said of one quest.
local function printQuestProbes(db)
    local function word(said)
        if type(said) ~= "table" then
            return "nothing"
        end
        return ("%s, level %s, %s, %s, %s, title %s"):format(said.haveData and "has its data" or "no data",
            tostring(said.level), said.trivial and "trivial" or "not trivial", said.completed and "done" or "not done",
            said.inLog and "in the log" or "not in the log", tostring(said.title))
    end
    for _, toon in ipairs(sortedKeys(db.questProbes or {})) do
        print("  Quest probes, " .. toon .. ":")
        for _, questID in ipairs(sortedKeys(db.questProbes[toon])) do
            local probe = db.questProbes[toon][questID]
            print(("    quest %s, toon of level %s  (%s, build %s)"):format(tostring(questID), tostring(probe.level),
                when(probe.at), tostring(probe.build)))
            print("        the client before:  " .. word(probe.before))
            if probe.asked then
                print(("        asked for its data: %s after %.2f s"):format(probe.came and "came" or "did not come",
                    probe.waited or 0))
            else
                print("        asked for its data: no, the client had it")
            end
            print("        the client after:   " .. word(probe.after))
            if #(probe.objectives or {}) == 0 then
                print("        objectives:         " .. (probe.hasObjectives and "none" or "the client gave no list"))
            end
            for index, objective in ipairs(probe.objectives or {}) do
                print(("        objective %d:        %s, needs %s, text %s"):format(index, tostring(objective.type),
                    tostring(objective.required), tostring(objective.text)))
            end
            for _, entry in ipairs(probe.items or {}) do
                print(("        item %s %s: the client's objectives %s it%s; the addon %s this quest for it (it names: %s)"):format(
                    tostring(entry.id), tostring(entry.name or entry.note),
                    entry.clientNamesIt and "name" or "do not name",
                    entry.clientObjectiveType and (" (as " .. tostring(entry.clientObjectiveType) .. ")") or "",
                    entry.addonNamesThisQuest and "names" or "does not name", tostring(entry.addonQuests)))
            end
            local app = probe.allTheThings or {}
            print("        AllTheThings:       " .. tostring(app.state))
            for _, group in ipairs(app.quest or {}) do
                print(("          the quest as %s: qis %s, cost %s, providers %s, qss %s, lvl %s, sourceQuests %s"):format(
                    tostring(group.where), tostring(group.qis), tostring(group.cost), tostring(group.providers),
                    tostring(group.qss), tostring(group.lvl), tostring(group.sourceQuests)))
            end
            if #(app.quest or {}) == 0 and app.state == "read" then
                print("          it has no such quest")
            end
            for _, itemID in ipairs(sortedKeys(app.items or {})) do
                local found = app.items[itemID]
                if #found == 0 then
                    print(("          item %s: not in its item, cost or quest item lists"):format(tostring(itemID)))
                end
                for _, where in ipairs(found) do
                    print(("          item %s listed under %s"):format(tostring(itemID), tostring(where)))
                end
            end
        end
    end
end

-- /cwtest questsources: the two sources of quest data against each other.
local function printQuestSources(db)
    local function byCount(map)
        local keys = sortedKeys(map)
        table.sort(keys, function(a, b)
            if map[a].count ~= map[b].count then return map[a].count > map[b].count end
            return tostring(a) < tostring(b)
        end)
        return keys
    end
    local function ids(list)
        local parts = {}
        for _, id in ipairs(list or {}) do parts[#parts + 1] = tostring(id) end
        return table.concat(parts, ", ")
    end
    for _, toon in ipairs(sortedKeys(db.questSources or {})) do
        local record = db.questSources[toon]
        print(("  Quest sources, %s, level %s  (%s, build %s)"):format(toon, tostring(record.level), when(record.at),
            tostring(record.build)))
        if record.note then
            print("    " .. tostring(record.note))
        end
        local quests, items = record.quests, record.items
        if quests then
            local versions, settings = record.versions or {}, record.settings or {}
            print(("    %s judges a quest both have; QuestieDB %s, AllTheThings %s; quests up to %s levels ahead, trivial ones %s"):format(
                tostring(record.judging), tostring(versions.QuestieDB), tostring(versions.AllTheThings),
                tostring(settings.levels), settings.trivial and "included" or "left out"))
            print(("    quests: %d in QuestieDB, %d of them in AllTheThings too"):format(quests.inQuestieDB or 0, quests.inBoth or 0))
            print(("      the same for an icon: %d for the same reason, %d for another"):format(quests.same or 0,
                quests.sameOtherReason or 0))
            print(("      another answer for an icon: %d"):format(quests.differ or 0))
            for _, states in ipairs(byCount(quests.states or {})) do
                local entry = quests.states[states]
                print(("        %5d  %s"):format(entry.count, states))
                for _, reasons in ipairs(byCount(entry.reasons or {})) do
                    local reason = entry.reasons[reasons]
                    print(("               %5d  %s  (quests %s)"):format(reason.count, reasons, ids(reason.examples)))
                end
            end
            if next(quests.otherReasons or {}) then
                print("      the same for an icon, by another reason (QuestieDB -> AllTheThings):")
                for _, reasons in ipairs(byCount(quests.otherReasons)) do
                    local entry = quests.otherReasons[reasons]
                    print(("        %5d  %s  (quests %s)"):format(entry.count, reasons, ids(entry.examples)))
                end
            end
            print(("      judged from AllTheThings: the level asked for was QuestieDB's for %d; the client's word was wanted and not held for %d, and QuestieDB's level stood in for %d of those"):format(
                quests.levelFilled or 0, quests.clientNotHeld or 0, quests.levelStoodIn or 0))
            if quests.clientRefused then
                print(("      kept out by the client's refusal of its data this session, on both sides: %d, %d of them by that alone for one of the sources (quests %s%s)"):format(
                    quests.clientRefused, quests.refusedAlone or 0, ids(quests.refusedQuests),
                    quests.clientRefused > #(quests.refusedQuests or {}) and ", ..." or ""))
            end
            if quests.tiesFilled then
                print(("      and of QuestieDB's, asked last: its ties to other quests kept %d out (%d of them behind the toon by those alone); a mark of reputation was its for %d"):format(
                    quests.tiesFilled, quests.tiesDecided or 0, quests.marksFilled or 0))
                for _, reason in ipairs(byCount(quests.ties or {})) do
                    local entry = quests.ties[reason]
                    print(("        %5d  %s  (quests %s)"):format(entry.count, reason, ids(entry.examples)))
                end
            end
        end
        if items then
            print(("    items: %d listed by either source, %d with a quest known, %d with a quest both have"):format(
                items.named or 0, items.withQuests or 0, items.withShared or 0))
            print(("      would come out another way judged from the other source: %d"):format(items.differ or 0))
            for _, kind in ipairs(byCount(items.kinds or {})) do
                local entry = items.kinds[kind]
                print(("        %5d  %s  (items %s)"):format(entry.count, kind, ids(entry.examples)))
            end
            local held = items.held or {}
            print(("      held by this toon, with a quest both have: %d, %d of them another way"):format(#held, items.heldDiffer or 0))
            for _, entry in ipairs(held) do
                if entry.differs then
                    print(("        %s %s (%s held): %s by QuestieDB; %s by AllTheThings"):format(tostring(entry.id),
                        tostring(entry.name), tostring(entry.owned), tostring(entry.QuestieDB), tostring(entry.AllTheThings)))
                    for _, quest in ipairs(entry.quests or {}) do
                        print("            quest " .. tostring(quest))
                    end
                end
            end
            for _, entry in ipairs(held) do
                if not entry.differs then
                    print(("        %s %s: the same (%s)"):format(tostring(entry.id), tostring(entry.name), tostring(entry.QuestieDB)))
                end
            end
        end
    end
end

-- Quest offers and hand-ins (CaerdonWardrobe_Tests/QuestOffers.lua): what the game showed of
-- doing a quest again, beside what each source has for it.
local function printQuestOffers(db, withDetail)
    -- A source's word in one of three: it has the quest as one to do again, as done once,
    -- or it has no word (it lacks the quest, or was not ready).
    local function side(value)
        if value == nil then return "no word" end
        if value == false then return "once" end
        return "again"
    end
    local function named(value)
        if value == nil then return "no word" end
        if value == false then return "once" end
        return tostring(value)
    end
    -- As QuestOffers.lua's GameWord: a hand-in is the surer word, and a list that says "not
    -- repeatable" is none.
    local function gameWord(record)
        local handIn = record.handIn
        if handIn and handIn.flaggedAfter == false then return "again", "handed in and not flagged as done after it" end
        if record.offer and record.offer.repeatable then return "again", "offered as one to do again" end
        if record.active and record.active.repeatable then return "again", "listed as one to do again" end
        if record.detail and (record.detail.daily or record.detail.weekly) then
            return "again", record.detail.daily and "its page calls it a daily" or "its page calls it a weekly"
        end
        if handIn and handIn.flaggedAfter == true then
            if handIn.unflaggedAt then
                return "again", "flagged as done after its hand-in and no longer at a later login (" .. when(handIn.unflaggedAt) .. ")"
            end
            return "once", "flagged as done after its hand-in"
        end
        return nil
    end
    local function line(questID, record)
        local sources = record.sources or {}
        local parts = {}
        local listed = record.offer or record.active
        if listed then
            parts[#parts + 1] = ("%s %s time%s (%s): repeatable %s, frequency %s"):format(record.offer and "offered" or "listed as taken",
                tostring(listed.times), listed.times == 1 and "" or "s", tostring(listed.via), tostring(listed.repeatable),
                tostring(listed.frequency))
        end
        if record.detail then
            parts[#parts + 1] = ("its page: daily %s, weekly %s"):format(tostring(record.detail.daily), tostring(record.detail.weekly))
        end
        local handIn = record.handIn
        if handIn then
            parts[#parts + 1] = ("handed in %s (%s time%s): flagged as done before %s, after %s%s"):format(when(handIn.at),
                tostring(record.handIns or 1), (record.handIns or 1) == 1 and "" or "s", tostring(handIn.flaggedBefore),
                tostring(handIn.flaggedAfter), handIn.unflaggedAt and (", no longer flagged " .. when(handIn.unflaggedAt)) or
                (handIn.checkedAt and (", still flagged " .. when(handIn.checkedAt)) or ""))
        end
        return ("%s %s: QuestieDB %s, AllTheThings %s; %s"):format(tostring(questID), tostring(record.title or "?"),
            named(sources.QuestieDB), named(sources.AllTheThings), table.concat(parts, "; "))
    end
    for _, toon in ipairs(sortedKeys(db.questOffers or {})) do
        local quests = (db.questOffers[toon] or {}).quests or {}
        local ids = sortedKeys(quests)
        print(("  Quest offers and hand-ins, %s: %d quests"):format(toon, #ids))
        -- By what the two sources say: how many were on a list, how many of those the list
        -- had as one to do again, how many were handed in, how many of those were not
        -- flagged as done after it.
        local groups, apart = {}, {}
        for _, questID in ipairs(ids) do
            local record = quests[questID]
            local sources = record.sources or {}
            local key = ("QuestieDB %s, AllTheThings %s"):format(side(sources.QuestieDB), side(sources.AllTheThings))
            local group = groups[key]
            if not group then
                group = { listed = 0, listedAgain = 0, pageAgain = 0, handedIn = 0, notFlagged = 0, reset = 0 }
                groups[key] = group
            end
            local listed = record.offer or record.active
            if listed then
                group.listed = group.listed + 1
                if (record.offer and record.offer.repeatable) or (record.active and record.active.repeatable) then
                    group.listedAgain = group.listedAgain + 1
                end
            end
            if record.detail and (record.detail.daily or record.detail.weekly) then
                group.pageAgain = group.pageAgain + 1
            end
            if record.handIn then
                group.handedIn = group.handedIn + 1
                if record.handIn.flaggedAfter == false then
                    group.notFlagged = group.notFlagged + 1
                elseif record.handIn.unflaggedAt then
                    group.reset = group.reset + 1
                end
            end
            local word, how = gameWord(record)
            if word then
                for _, source in ipairs({ "QuestieDB", "AllTheThings" }) do
                    local has = sources[source]
                    -- "Once" by the flag says nothing against a daily, flagged until its reset.
                    if (word == "again" and has == false) or (word == "once" and has == "repeatable") then
                        apart[#apart + 1] = ("%s: %s; %s has it as %s"):format(line(questID, record), how, source,
                            has == false and "done once" or named(has))
                    end
                end
            end
        end
        for _, key in ipairs(sortedKeys(groups)) do
            local group = groups[key]
            print(("    %s: on a list %d, %d of them as one to do again; a daily or weekly by its page %d; handed in %d, %d of them not flagged as done after it, %d more no longer flagged at a later login")
                :format(key, group.listed, group.listedAgain, group.pageAgain, group.handedIn, group.notFlagged, group.reset))
        end
        if #apart > 0 then
            print("    the game and a source apart:")
            for _, text in ipairs(apart) do print("      " .. text) end
        else
            print("    the game and a source apart: none")
        end
        if withDetail then
            for _, questID in ipairs(ids) do print("      " .. line(questID, quests[questID])) end
        end
    end
end

local function printSources(db)
    for _, toon in ipairs(sortedKeys(db.sources)) do
        local record = db.sources[toon]
        print(("  Appearance sources, %s (%s, build %s):"):format(toon, when(record.at), tostring(record.build)))
        print(("    %s items looked at (drawn this session or equipped), %s with an appearance (%s of them found by trying the item on); %s appearances, %s sources from %s items")
            :format(figure(record.itemsLooked), figure(record.itemsWithAppearance), figure(record.itemsTriedOn),
                figure(record.appearances), figure(record.sources), figure(record.sourceItems)))
        local refused = record.refused
        if refused and refused.distinct > 0 then
            print(("    refused by the client before the probe (seconds after the tests' load): %s%s"):format(
                table.concat(describeRefused(refused.items), ", "), refused.distinct > #refused.items and ", ..." or ""))
        else
            print("    the client had refused no item before the probe")
        end
        if #(record.unexplained or {}) > 0 then
            print("    refused, and no drawn item's appearance leads there: " .. inline(record.unexplained))
        end
        if #(record.sourcesWithoutItem or {}) > 0 then
            print("    sources without an item ID: " .. inline(record.sourcesWithoutItem))
        end
        print(("    source items the client has no data for: %s%s"):format(figure(record.missingCount),
            (record.missingCount or 0) > #(record.missing or {}) and (", the first %d listed"):format(#record.missing) or ""))
        for _, entry in ipairs(record.missing or {}) do
            local sources = {}
            for _, sourceID in ipairs(sortedKeys(entry.sources)) do
                sources[#sources + 1] = ("%s of appearance %s"):format(tostring(sourceID), tostring(entry.sources[sourceID]))
            end
            print(("      item %s: exists %s, cached %s, refused %s times before, the addon %s; source %s"):format(
                tostring(entry.itemID), tostring(entry.exists), tostring(entry.cached), figure(entry.refusedBefore),
                entry.addonGaveUp and "stopped loading it" or "has not marked it as failed", table.concat(sources, ", ")))
            for _, owner in ipairs(entry.owners or {}) do
                print(("          reached from %s (item %s), drawn by %s%s"):format(plainText(owner.link), tostring(owner.itemID),
                    tostring(owner.drawnBy), owner.triedOn and "; its look is not in the collection, the addon found it by trying the item on" or ""))
            end
            if (entry.ownerCount or 0) > #(entry.owners or {}) then
                print(("          and %d more"):format(entry.ownerCount - #entry.owners))
            end
            for _, step in ipairs(entry.steps or {}) do
                local events = {}
                for _, name in ipairs(sortedKeys(step.events or {})) do
                    local seen = step.events[name]
                    events[#events + 1] = ("%s x%d (%s) after %s ms"):format(name, seen.count,
                        seen.ok and "loaded" or "refused", figure(seen.afterMs))
                end
                print(("          %-36s returned %-28s %s%s"):format(step.call, plainText(step.returned),
                    #events > 0 and ("then " .. table.concat(events, ", ")) or "no answer",
                    ((step.draws or 0) > 0 or (step.refreshes or 0) > 0)
                        and (" [the addon drew %d and refreshed %d meanwhile: not clean]"):format(step.draws, step.refreshes) or ""))
            end
            if entry.steps then
                print(("          asked for by: %s; cached afterwards: %s"):format(
                    #entry.askedBy > 0 and table.concat(entry.askedBy, ", ") or "none of the calls tried", tostring(entry.cachedAfter)))
            end
        end
    end
end

local function printSearch(db)
    for _, toon in ipairs(sortedKeys(db.search)) do
        local record = db.search[toon]
        print(("  Items found for the verdict tests, %s (%s; %s, build %s):"):format(toon, tostring(record.sig), when(record.at),
            tostring(record.build)))
        print(("    %s of %s appearances looked at, %s items asked for, %s did not load, %s s; stopped because: %s"):format(
            figure(record.appearancesLooked), figure(record.appearancesKnown), figure(record.itemsAsked),
            figure(record.itemsNotLoaded), figure(record.seconds), tostring(record.stoppedBy)))
        for _, id in ipairs(sortedKeys(record.tests)) do
            local test = record.tests[id]
            print(("    %s: %d items; the test expects %s"):format(id, #test.found,
                #test.expected > 0 and table.concat(test.expected, " / ") or "nothing yet (no kind of toon defined)"))
            print("        shape: " .. inline(test.shape))
            for _, found in ipairs(test.found) do
                local facts = found.facts or {}
                print(("        item %-7s %-34s addon says %-10s %s, class %s/%s, level %s, item level %s, bind %s, appearance %s, usable %s"):format(
                    tostring(found.itemID), "[" .. tostring(facts.name) .. "]", tostring(found.status), tostring(facts.equipLoc),
                    tostring(facts.classID), tostring(facts.subClassID), tostring(facts.minLevel), tostring(facts.itemLevel),
                    tostring(facts.bindType), tostring(facts.appearanceID), tostring(facts.canUse)))
            end
        end
    end
end

-- What the items of the classes Consumable and Recipe teach, by shape (/cwtest teaches).
-- The shapes that were asked about come first, with every item kept for them.
local function printTeaches(db)
    local record = db.teaches
    if type(record) ~= "table" or not record.build then
        print("  What teaches what: never asked (/cwtest teaches)")
        return
    end
    local function counts(map)
        local parts = {}
        for _, name in ipairs(sortedKeys(map or {})) do
            parts[#parts + 1] = ("%s %s"):format(name, figure(map[name]))
        end
        return #parts > 0 and table.concat(parts, ", ") or "none"
    end
    print(("  What teaches what (%s, build %s, %s; %s run(s), %s s):"):format(when(record.at), tostring(record.build),
        tostring(record.toon), tostring(record.runs), figure(record.seconds)))
    print(("    %s; %s item IDs looked at, the last with a record %s%s"):format(tostring(record.stoppedBy or "still running when saved"),
        figure(record.looked), tostring(record.lastRecord),
        record.done and "" or (" (NOT OVER: /cwtest teaches goes on from item %s)"):format(tostring(record.cursor))))
    print(("    the client has a record of: %s; loaded: %s; not loaded %s; without a tooltip %s"):format(counts(record.records),
        counts(record.loaded), figure(record.notLoaded), figure(record.noTooltip)))
    print(("    the toon's professions: %s; a profession window ready: %s; lists the addon has recorded for it: %s"):format(
        #(record.professions or {}) > 0 and table.concat(record.professions, ", ") or "none", tostring(record.tradeSkillReady),
        #(record.recordedLists or {}) > 0 and table.concat(record.recordedLists, ", ") or "none"))
    local shapes = sortedKeys(record.shapes or {})
    for _, askedPass in ipairs({ true, false }) do
        print(askedPass and "    shapes that were asked about:" or "    the other shapes:")
        local any = false
        for _, shape in ipairs(shapes) do
            local tally = record.shapes[shape]
            if (tally.asked == true) == askedPass then
                any = true
                print(("      %5s  %s"):format(figure(tally.count), shape))
                for _, example in ipairs(tally.examples or {}) do
                    local parts = { ("item %s [%s]"):format(tostring(example.id), tostring(example.name)) }
                    if example.spell then
                        parts[#parts + 1] = ("teaches %s [%s]"):format(tostring(example.spell), tostring(example.spellName))
                    end
                    if example.tradeSkill then parts[#parts + 1] = "of " .. tostring(example.tradeSkill) end
                    if example.infoName then parts[#parts + 1] = ("recipe info [%s]"):format(tostring(example.infoName)) end
                    if example.skillLine then parts[#parts + 1] = ("\"%s\""):format(tostring(example.skillLine)) end
                    if example.classLine then parts[#parts + 1] = ("\"%s\""):format(tostring(example.classLine)) end
                    if example.levelLine then parts[#parts + 1] = ("\"%s\""):format(tostring(example.levelLine)) end
                    if example.spells then parts[#parts + 1] = "all its teaching lines: " .. tostring(example.spells) end
                    print("             " .. table.concat(parts, ", "))
                end
            end
        end
        if not any then
            print("      none")
        end
    end
end

local function printTraces(db)
    local traces = db.traces
    if not traces or not traces.ids then
        return
    end
    print(("  Who asked for items %s (%s, %s, build %s; %s functions hooked for %s s):"):format(inline(traces.ids),
        tostring(traces.toon), when(traces.started), tostring(traces.build), figure(traces.hooked), figure(traces.seconds)))
    local refusedBy = {}
    for _, item in ipairs(traces.refused and traces.refused.items or {}) do refusedBy[item.id] = item end
    for _, itemID in ipairs(traces.ids) do
        local item = refusedBy[itemID]
        local calls = 0
        for _, call in ipairs(traces.calls or {}) do
            if call.id == itemID then calls = calls + call.count end
        end
        print(("    item %s: %s; %d calls seen that name it"):format(tostring(itemID),
            item and ("refused %d times (item info %d, load %d), first %s s after the tests' load"):format(
                item.info + item.load + item.duringTests, item.info, item.load, figure(item.first)) or "not refused this session",
            calls))
        for _, call in ipairs(traces.calls or {}) do
            if call.id == itemID then
                print(("        x%d %s at %s s, called from: %s%s"):format(call.count, tostring(call.fn), figure(call.first),
                    #(call.addons or {}) > 0 and table.concat(call.addons, " < ") or "(no addon on the stack)",
                    call.during and (", while drawing %s for %s"):format(plainText(call.during), tostring(call.drawnBy)) or ""))
                local shown = 0
                for line in tostring(call.stack):gmatch("[^\n]+") do
                    if shown < 7 and not line:find("CaerdonWardrobe_Tests", 1, true) then
                        shown = shown + 1
                        print("            " .. line:sub(1, 150))
                    end
                end
            end
        end
    end
    if traces.more then
        print(("    and %d more distinct calls than are kept"):format(traces.more))
    end
end

-- Bag states that were checked when an item showed one. A case nobody has carried an item for
-- is listed as not seen: that is the coverage.
local SIGHTING_CASES = { "openable", "locked", "readable", "readableForQuest", "refundable", "soulbound", "bindOnEquip",
    "accountBindType", "lootOnCooldown", "longCooldown" }

-- What made item data leave the client's cache (/cwtest cache). A mark is where an item was
-- first found gone: seconds while idle, items loaded since in the stream; "-" is one still
-- there.
local function printItemCacheEvictions(db)
    local evictions = db.itemCacheEvictions or {}
    if #evictions == 0 then
        return
    end
    print("  Item cache emptied on purpose (/cwtest cache evict; newest last):")
    for _, eviction in ipairs(evictions) do
        print(("    %s  [%s, %s]  %s of %s worn pieces without data after %s other items; %s once the addon had refreshed with no window open"):format(
            when(eviction.at), tostring(eviction.toon), tostring(eviction.build), tostring(eviction.gone), tostring(eviction.worn),
            tostring(eviction.loaded), tostring(eviction.goneAfterRefresh)))
    end
end

local function printItemCache(db)
    local runs = db.itemCache or {}
    if #runs == 0 then
        print("  Item cache: never measured (/cwtest cache)")
        printItemCacheEvictions(db)
        return
    end
    print("  Item cache (what makes item data leave it; newest last):")
    local function marks(result)
        local parts = {}
        for _, gone in ipairs(result.gone or {}) do
            if gone == false then
                parts[#parts + 1] = "-"
            elseif type(gone) == "table" then
                parts[#parts + 1] = ("%s s after %s"):format(tostring(gone.at), tostring(gone.asked))
            else
                parts[#parts + 1] = tostring(gone)
            end
        end
        return ("%d of %d still there%s; gone at: %s"):format(result.left or 0, result.items or 0,
            (result.back or 0) > 0 and (", %d came back"):format(result.back) or "", table.concat(parts, ", "))
    end
    local function answers(found)
        return ("%s pieces: cached by ID %s, by slot %s; by slot: level %s, link %s, tooltip %s; inventory link %s; instant info by ID %s\n" ..
            "          by link (asked after those, and asking brings the data back): Pawn %s, level %s, stats %s, tooltip %s, item info %s; item info by ID %s"):format(
            tostring(found.pieces), tostring(found.cachedByID or found.byID), tostring(found.cachedBySlot or found.byLocation),
            tostring(found.levelBySlot), tostring(found.linkBySlot), tostring(found.tooltipBySlot), tostring(found.inventoryLink),
            tostring(found.instantByID), tostring(found.pawnByLink), tostring(found.levelByLink), tostring(found.statsByLink),
            tostring(found.tooltipByLink), tostring(found.infoByLink or found.byLink), tostring(found.infoByID))
    end
    for _, run in ipairs(runs) do
        print(("    %s  [%s, %s, %s fps]"):format(when(run.at), tostring(run.toon), tostring(run.build), tostring(run.framerate)))
        if run.wornAtStart then
            print("      worn pieces as found: " .. answers(run.wornAtStart))
        end
        local idle = run.idle
        if idle then
            print(("      idle, %s s, read every %s s (item events meanwhile: info %s, load %s):"):format(tostring(idle.seconds),
                tostring(run.sample), tostring(idle.events and idle.events.info), tostring(idle.events and idle.events.load)))
            print("        left alone:        " .. marks(idle.untouched))
            if idle.touched then
                print(("        touched every 2 s: %s; found gone on a touch %s times"):format(marks(idle.touched), tostring(idle.touchedMisses)))
            end
            if idle.late then
                local late = {}
                for _, entry in ipairs(idle.late) do
                    late[#late + 1] = ("at %s s %s of %s"):format(tostring(entry.at), tostring(entry.there), tostring(entry.of))
                end
                print("        not read until:    " .. table.concat(late, "; "))
            end
            print("        worn:              " .. marks(idle.worn))
        end
        local collect = run.collect
        if collect then
            print(("      the Lua collector run once (%s KB to %s KB): %s of %s there at once, %s after 2 s; worn %s and %s of %s"):format(
                tostring(collect.kbBefore), tostring(collect.kbAfter), tostring(collect.leftAtOnce), tostring(collect.items),
                tostring(collect.leftAfter2), tostring(collect.wornLeftAtOnce), tostring(collect.wornLeftAfter2), tostring(collect.worn)))
        end
        local pressure = run.pressure
        if pressure then
            print(("      under %s other items asked for in %s s, not waited for (item events: info %s, load %s):"):format(tostring(pressure.asked),
                tostring(pressure.seconds), tostring(pressure.events and pressure.events.info), tostring(pressure.events and pressure.events.load)))
            print("        loaded before:     " .. marks(pressure.probes))
            print("        worn:              " .. marks(pressure.worn))
        end
        local stream = run.stream
        if stream then
            print(("      stream: %s other items loaded a hundred at a time, each hundred waited for (%s did not load), in %s s (item events: info %s, load %s);"):format(
                tostring(stream.loaded), tostring(stream.failed), tostring(stream.seconds), tostring(stream.events and stream.events.info),
                tostring(stream.events and stream.events.load)))
            print("        a mark is how many of them had loaded when the item was first found gone")
            print("        loaded before, left alone:   " .. marks(stream.untouched))
            print(("        loaded before, touched after every hundred: %s; found gone on a touch %s times"):format(marks(stream.touched),
                tostring(stream.touchedMisses)))
            print("        worn:                        " .. marks(stream.worn))
            for _, group in ipairs(stream.order or {}) do
                print(("        loaded after %5s:          %s"):format(tostring(group.loadedAt), marks(group)))
            end
        end
        local size = run.size
        if size then
            print(("      size: of the stream's %s items %s are still there, the newest %s in a row; in the order loaded (+ there, - gone): %s"):format(
                tostring(size.of), tostring(size.there), tostring(size.newestInARow), table.concat(size.runs or {}, " ")))
        end
        if run.evicted then
            print(("      worn pieces whose data was gone (first after %s loaded): %s"):format(tostring(run.evicted.firstGoneAfter), answers(run.evicted)))
        end
        local back = run.back
        if back then
            print(("      asked for again: %s of %s were gone; there in the same frame %s; all there %s after %s frames, %s s"):format(
                tostring(back.wereGone), tostring(back.pieces), tostring(back.thereInTheSameFrame), tostring(back.all),
                tostring(back.frames), tostring(back.seconds)))
        end
    end
    printItemCacheEvictions(db)
end

local function printSightings(db)
    local sightings = db.sightings or {}
    print("  Bag states (checked when an item showed one):")
    local listed = {}
    local function printCase(case)
        listed[case] = true
        local records = sightings[case] or {}
        local keys = sortedKeys(records)
        if #keys == 0 then
            print(("    %-16s not seen yet"):format(case))
            return
        end
        local counts = {}
        for _, key in ipairs(keys) do
            counts[records[key].result] = (counts[records[key].result] or 0) + 1
        end
        print(("    %-16s %d items: %s"):format(case, #keys, inline(counts)))
        table.sort(keys, function(a, b) return (records[a].at or 0) > (records[b].at or 0) end)
        for _, key in ipairs(keys) do
            local record = records[key]
            print(("      %-8s %s  status %s, binding %s  (%s, %s, bag %s slot %s, addon %s)%s"):format(
                tostring(record.result), plainText(record.link or key), tostring(record.status),
                tostring(record.binding), when(record.at), tostring(record.toon), tostring(record.bag),
                tostring(record.slot), tostring(record.subjectVersion),
                record.message and ("\n          " .. record.message) or ""))
            if record.linkStatus ~= nil then
                print(("          the bare link alone, asked first: status %s"):format(
                    record.linkStatus == "" and "(none)" or tostring(record.linkStatus)))
            end
            if record.result ~= "pass" or sections.sightings then
                print("          facts:   " .. inline(record.facts or {}))
                if record.why then print("          binding: " .. inline(record.why)) end
            end
            if record.previous then
                print(("          before:  %s, status %s, binding %s (%s, addon %s)"):format(
                    tostring(record.previous.result), tostring(record.previous.status),
                    tostring(record.previous.binding), when(record.previous.at),
                    tostring(record.previous.subjectVersion)))
            end
            for index, line in ipairs(record.tooltip or {}) do
                print(("          line %2d: %s"):format(index, inline(line)))
            end
            for index, line in ipairs(record.slotTooltip or {}) do
                print(("          slot line %2d: %s"):format(index, inline(line)))
            end
        end
    end
    for _, case in ipairs(SIGHTING_CASES) do
        printCase(case)
    end
    for _, case in ipairs(sortedKeys(sightings)) do
        if not listed[case] then
            printCase(case)
        end
    end
end

-- Per integration and version of the other addon: whether its hook points were found, over
-- every session recorded with that version.
local function printIntegrations(db)
    local integrations = db.integrations or {}
    local features = sortedKeys(integrations)
    if #features == 0 then
        print("  Integrations: none recorded (a record is written at the end of a session)")
        return
    end
    print("  Integrations (hook points over the sessions recorded per version of the other addon):")
    for _, feature in ipairs(features) do
        local versions = integrations[feature]
        local keys = sortedKeys(versions)
        table.sort(keys, function(a, b) return (versions[a].at or 0) > (versions[b].at or 0) end)
        for _, version in ipairs(keys) do
            local record = versions[version]
            local found, needed = 0, 0
            for _, label in ipairs(sortedKeys(record.points)) do
                local point = record.points[label]
                if not point.optional and not point.undeclared then
                    needed = needed + 1
                    if point.found > 0 then found = found + 1 end
                end
            end
            print(("    %-8s %s (%s %s): %d of %d hook points found, %d draws in %d sessions  (last %s, %s, addon %s)"):format(
                tostring(record.verdict), feature, tostring(record.addon), tostring(version), found, needed,
                record.draws or 0, record.sessions or 0, when(record.at), tostring(record.toon),
                tostring(record.subjectVersion)))
            if not record.initFinished then
                print("        its Init did not finish in the last session")
            end
            for _, label in ipairs(sortedKeys(record.points)) do
                local point = record.points[label]
                if point.found == 0 or point.undeclared or sections.integrations then
                    print(("        %s%s%s: found in %d sessions, missing in %d, not reached in %d"):format(label,
                        point.optional and " (optional)" or "", point.undeclared and " (not declared)" or "",
                        point.found, point.missing, point.notReached))
                end
            end
        end
    end
end

-- The bag addon rotation: the run in progress, the finished runs, the last check outside a run.
local function printRotationStop(record, indent)
    local title = tostring(record.stop)
    if record.isAddon and record.version and record.version ~= "" then
        title = title .. " " .. record.version
    end
    print(("%s%-8s %s: %d buttons checked, %d as the addon draws them  (%s%s)"):format(indent, tostring(record.verdict),
        title, record.checked or 0, record.same or 0, when(record.at), record.forced and ", asked for with Check now" or ""))
    if (record.checked or 0) > 0 then
        print(("%s    drawn again by the refresh: %d, picture read on %d, slot named by %d buttons; %d of %d filled slots on screen"):format(
            indent, (record.checked or 0) - (record.notRedrawn or 0), record.picturesRead or 0, record.slotsNamed or 0,
            (record.slotsFilled or 0) - (record.notShownCount or 0), record.slotsFilled or 0))
    end
    for _, name in ipairs(sortedKeys(record.features)) do
        local feature = record.features[name]
        print(("%s    drawn by %s%s: %d visible buttons, %d not visible%s"):format(indent, name,
            feature.expected and "" or " (not this stop's feature)", feature.visible or 0, feature.hidden or 0,
            feature.requests and ("; this session %d requests (%d for an empty slot), %d draws"):format(feature.requests,
                feature.emptyRequests or 0, feature.draws or 0) or ""))
    end
    for _, entry in ipairs(record.integrations or {}) do
        print(("%s    integration %s: %s, %s"):format(indent, tostring(entry.feature), tostring(entry.verdict),
            tostring(entry.summary)))
    end
    for _, reason in ipairs(record.reasons or {}) do
        print(indent .. (record.verdict == "fail" and "    FAIL: " or "    ") .. plainText(reason))
    end
    for _, problem in ipairs(record.problems or {}) do
        print(("%s      %s (bag %s slot %s, %s): %s"):format(indent, plainText(problem.link), tostring(problem.bag),
            tostring(problem.slot), tostring(problem.feature), plainText(problem.what)))
    end
    for _, note in ipairs(record.notes or {}) do
        -- An integration that is waiting has its own line above.
        if not note:find("^integration ") then
            print(indent .. "    note: " .. plainText(note))
        end
    end
    if sections.rotation and record.notShown and #record.notShown > 0 then
        local links = {}
        for index, link in ipairs(record.notShown) do links[index] = plainText(link) end
        print(indent .. "    no visible button for: " .. table.concat(links, ", "))
    end
end

local function printRotationRun(run, indent)
    for index, stop in ipairs(run.stops or {}) do
        local record = run.results and run.results[stop]
        if record then
            printRotationStop(record, indent)
        else
            print(("%s%-8s %s"):format(indent, index == run.index and "here" or "to come", tostring(stop)))
        end
    end
end

local function printRotation(db)
    local rotation = db.rotation or {}
    local history = rotation.history or {}
    if not rotation.run and #history == 0 and not rotation.single then
        print("  Rotation: never run (/cwtest rotation start)")
        return
    end
    print("  Rotation (every installed bag addon in turn; each visible bag button against what the addon draws for its slot):")
    if rotation.run then
        local run = rotation.run
        print(("    In progress on %s since %s, addon %s: stop %s of %d, phase %s"):format(tostring(run.toon),
            when(run.startedAt), tostring(run.subjectVersion), tostring(run.index), #(run.stops or {}), tostring(run.phase)))
        printRotationRun(run, "      ")
    end
    for index = #history, 1, -1 do
        local run = history[index]
        print(("    %s %s on %s, addon %s, build %s, started %s"):format(run.aborted and "Stopped early" or "Finished",
            when(run.finishedAt), tostring(run.toon), tostring(run.subjectVersion), tostring(run.build), when(run.startedAt)))
        printRotationRun(run, "      ")
        if run.comparedWith then
            print(("      against the run of %s (addon %s): %d things shown differently"):format(when(run.comparedWith.at),
                tostring(run.comparedWith.subjectVersion), run.changeCount or 0))
            for _, change in ipairs(run.changes or {}) do
                print(("        %s: %s %s"):format(tostring(change.stop), plainText(change.link or ""), plainText(change.summary)))
            end
        end
    end
    if rotation.single then
        print("    Last check outside a run:")
        printRotationStop(rotation.single, "      ")
    end
end

-- Sales and mails made from code (/cwtest sell, /cwtest mail), and the buyback rows at each
-- merchant beside what the last one left.
local function printTransfers(db, withDetail)
    local store = db.transfers or {}
    local sells, mails, buyback = store.sells or {}, store.mails or {}, store.buyback or {}
    if #sells == 0 and #mails == 0 and #buyback == 0 and not next(store.names or {}) then
        return
    end
    local function events(record, indent)
        for _, entry in ipairs(record.events or {}) do
            print(("%s%6d ms  %s%s"):format(indent, entry.ms or 0, tostring(entry.event),
                entry.args and ("  " .. plainText(inline(entry.args))) or ""))
        end
    end
    local function named(names, row)
        local itemID, count = tostring(row):match("^(%d+):(%d+)$")
        return ("%s x%s"):format(tostring(names and names[itemID] or ("item " .. tostring(itemID))), tostring(count))
    end
    print("  Sales and mails made from code:")
    for _, run in ipairs(sells) do
        print(("    %s  %s  %s  at %s: sold %d of %d, %s%s"):format(when(run.at), tostring(run.build), tostring(run.toon),
            tostring(run.merchant), run.sold or 0, run.asked or 0,
            run.how == "direct" and "the first call with the command's key press behind it" or "no click behind any call",
            run.stopped and ("; stopped: " .. run.stopped) or ""))
        for _, sale in ipairs(run.sales or {}) do
            local parts = { ("      %2d. %s: %s"):format(sale.index or 0, named(run.names, (sale.itemID or 0) .. ":" .. (sale.count or 0)),
                tostring(sale.result)) }
            if sale.result == "sold" then
                parts[#parts + 1] = ("%s ms, %s copper, rows %s -> %s"):format(figure(sale.ms), figure(sale.gained),
                    figure(sale.countBefore), figure(sale.countAfter))
            end
            for _, entry in ipairs(sale.come or {}) do
                parts[#parts + 1] = "new at row " .. tostring(entry.at)
            end
            -- Alike is told from the rows before where the record does not say it (a record
            -- from before the probe did): the rows after, with the one that went put back.
            local likeIt = {}
            for _, row in pairs(sale.rows or {}) do
                likeIt[row] = (likeIt[row] or 0) + 1
            end
            for _, entry in ipairs(sale.gone or {}) do
                local alike = entry.alike or ((likeIt[entry.row] or 0) + 1)
                if alike > 1 then
                    parts[#parts + 1] = ("GONE: %s, one of %d rows alike (which of them is not told)"):format(
                        named(run.names, entry.row), alike)
                else
                    parts[#parts + 1] = ("GONE from row %s: %s"):format(tostring(entry.at), named(run.names, entry.row))
                end
            end
            if sale.forbiddenCall then parts[#parts + 1] = "refused: " .. tostring(sale.forbiddenCall) end
            if sale.errorText then parts[#parts + 1] = "the game said: " .. plainText(sale.errorText) end
            if sale.callErrors then parts[#parts + 1] = "error: " .. plainText(inline(sale.callErrors)) end
            print(table.concat(parts, ", "))
            if withDetail or sale.result ~= "sold" then
                events(sale, "          ")
                for index, line in ipairs(sale.slotLines or {}) do
                    print(("          line %d (type %s): %s"):format(index, tostring(line.type), plainText(line.text)))
                end
            end
            if withDetail and sale.rows then
                local rows = {}
                for _, index in ipairs(sortedKeys(sale.rows)) do
                    rows[#rows + 1] = ("%s=%s"):format(tostring(index), named(run.names, sale.rows[index]))
                end
                print("          rows: " .. table.concat(rows, "; "))
            end
        end
    end
    for _, record in ipairs(mails) do
        local steps = record.steps or {}
        print(("    %s  %s  %s -> %s: %s x%s: %s%s"):format(when(record.at), tostring(record.build), tostring(record.toon),
            tostring(record.target), tostring(record.name or record.itemID), tostring(record.count), tostring(record.result),
            record.confirmed and " AFTER THE GAME'S CONFIRMATION" or ""))
        print(("      %s; picked up %s, attached %s, send called %s; postage %s; the Send tab %s"):format(
            record.how == "direct" and "the calls with the command's key press behind them" or "no click behind any call",
            tostring(steps.pickup), tostring(steps.attach), tostring(steps.send), figure(record.postage),
            record.sendTabShown and "was shown" or "was not shown"))
        if record.nameBy then
            print(("      the name: %s"):format(record.nameBy == "client" and "as the client lists it among the account's characters"
                or record.nameBy == "typed" and "the second name as typed, the client listing none of the account for the toon"
                or "the addon's record of the toon"))
        end
        print(("      the toon: %d of the addon's saved tables have it; a friend: %s; this toon in a guild: %s; mails sent to it before: %s (%s this session)"):format(
            record.targetRecords or 0, tostring(record.friend), tostring(record.inGuild), figure(record.sentBefore),
            figure(record.sentBeforeThisSession)))
        local marks = {}
        for _, mark in ipairs({ "confirm", "sent", "failed", "forbidden", "cancelled" }) do
            if record[mark] then marks[#marks + 1] = ("%s at %s ms"):format(mark, figure(record[mark])) end
        end
        if record.answeredMs then marks[#marks + 1] = ("the wait for the answer ended at %s ms"):format(figure(record.answeredMs)) end
        if record.forbiddenCall then marks[#marks + 1] = "refused: " .. tostring(record.forbiddenCall) end
        if record.errorText then marks[#marks + 1] = "the game said: " .. plainText(record.errorText) end
        if record.callErrors then marks[#marks + 1] = "error: " .. plainText(inline(record.callErrors)) end
        if record.detached then marks[#marks + 1] = "the pile was taken back from the unsent mail" end
        if record.leftAttached then marks[#marks + 1] = "the pile was left on the unsent mail" end
        if #marks > 0 then print("      " .. table.concat(marks, "; ")) end
        if withDetail or record.result ~= "sent" or record.confirmed then
            events(record, "          ")
        end
    end
    for _, toon in ipairs(sortedKeys(store.names)) do
        local names = store.names[toon]
        print(("    Names, %s  %s  %s:"):format(when(names.at), tostring(names.build), tostring(toon)))
        print(("      UnitName: %s; UnitNameUnmodified: %s; UnitFullName: %s; GetRealmName: \"%s\"; regional unique names: %s"):format(
            inline(names.unitName or {}), inline(names.unmodified or {}), inline(names.fullName or {}),
            tostring(names.realmName), tostring(names.regionalUnique)))
        for _, first in ipairs(sortedKeys(names.account)) do
            local listed = names.account[first]
            print(("      %s: %s"):format(tostring(first), #listed > 0 and ("the client lists " .. table.concat(listed, ", "))
                or "the client lists none of the account"))
        end
    end
    if #buyback > 0 then
        print("    The buyback rows as a merchant's window opened, beside what the last one left:")
        for _, seen in ipairs(buyback) do
            print(("      %s  %s  %s: %s rows, %s left %s s before at %s: %s%s"):format(when(seen.at), tostring(seen.build),
                tostring(seen.merchant), figure(seen.count), figure(seen.lastCount), figure(seen.seconds),
                tostring(seen.lastMerchant), seen.same and "the same rows" or "NOT the same rows",
                seen.sameSession and "" or " (a reload or a login between)"))
        end
    end
end

local function printErrors(db)
    if #(db.errors or {}) == 0 then
        return
    end
    print("  Errors in the tests themselves:")
    for _, entry in ipairs(db.errors) do
        print(("    %s  %s: %s"):format(when(entry.at), tostring(entry.where), plainText(entry.message)))
        if entry.stack then
            for line in tostring(entry.stack):gmatch("[^\n]+") do print("        " .. line) end
        end
    end
end

------------------------------------------------------------------------------------------

for _, file in ipairs(files) do
    print("== " .. file.label)
    -- Parsed, not compiled: a toon with several hundred items makes a file Lua cannot load
    -- as a chunk (tools/savedvars.lua).
    local env, err = SavedVars.Read(file.path)
    if not env then
        print("  cannot read " .. file.path .. ": " .. tostring(err))
    else
        local db = env.CaerdonWardrobeTestsDB
        if type(db) ~= "table" then
            print("  no results in " .. file.path)
        else
            if wants("sessions") then printSessions(db) end
            if wants("contracts") or sections.detail then printContracts(db, sections.detail) end
            if wants("verdicts") then printVerdicts(db) end
            if wants("snapshot") then printSnapshots(db) end
            if wants("timing") then printTiming(db) end
            if wants("counters") then printCounters(db) end
            if wants("journal") then printJournal(db) end
            if wants("probes") then printProbes(db) end
            if wants("probes") then printQuestProbes(db) end
            if wants("questsources") then printQuestSources(db) end
            if wants("questoffers") then printQuestOffers(db, sections.detail) end
            if wants("sources") then printSources(db) end
            if wants("search") then printSearch(db) end
            if wants("teaches") then printTeaches(db) end
            if wants("traces") then printTraces(db) end
            if wants("sightings") then printSightings(db) end
            if wants("cache") then printItemCache(db) end
            if wants("integrations") then printIntegrations(db) end
            if wants("rotation") then printRotation(db) end
            if wants("transfers") then printTransfers(db, sections.detail) end
            if wants("errors") then printErrors(db) end
        end
    end
    print("")
end
