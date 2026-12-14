local source = assert(arg[1], "pass the Bag Steward directory")
local bs = {}
local function loadAddon(file)
    assert(loadfile(source.."/"..file..".lua"))("BagSteward", bs)
end
loadAddon("Engine")

local function check(actual, expected, label)
    assert(actual == expected, label..": expected "..tostring(expected)..", got "..tostring(actual))
end

local function item(id, count, slot)
    return {id=id, bag=0, slot=slot, count=count, name="Fixture material "..id,
        link="item:"..id, guid="guid"..id.."-"..slot, bound=false, loaded=true,
        requiredLevel=1, quality=1, classID=7, subClassID=0, maxStack=20,
        equipLoc="", vendor=10, revision=0}
end

-- Check every physical unit and reject duplicate destinations, invalid amounts
-- and results that silently lose some or all of a mixed stack.
local function quantities(row)
    local totals, sum = {}, 0
    for _, part in ipairs(assert(row.allocations, "missing allocation")) do
        assert(part.units > 0 and part.units == math.floor(part.units), "nonpositive or fractional allocation")
        totals[part.route] = (totals[part.route] or 0) + part.units
        sum = sum + part.units
    end
    check(sum, row.item.count, "each physical unit has exactly one destination")
    return totals
end

local function claim(kind, route, units, sourceName)
    return {kind=kind, route=route, units=units, reason=sourceName, source=sourceName}
end
local function base(count)
    return {item=item(881001, count, 1), count=count, verdict="Vendor", letter="V", vendor=count*10,
        loss=count*10, reason="Vendor value", saleForUnits=function(n)
            return {verdict="Vendor", letter="V", vendor=n*10, loss=n*10, reason="Vendor value"}
        end}
end
local function permutations(values, pos, fn)
    if pos > #values then fn(values); return end
    for i=pos,#values do
        values[pos], values[i] = values[i], values[pos]
        permutations(values, pos+1, fn)
        values[pos], values[i] = values[i], values[pos]
    end
end

local project = claim("project", "Keep", 6, "Artisan project")
local order = claim("order", "Bank", 7, "Requested material")
local storage = claim("storage", "Bank", 20, "Possible future use")
local baseline = base(17)
local runs = 0
permutations({storage, project, order}, 1, function(candidates)
    local row = bs.ResolveStack(baseline, candidates, {storagePlanned=true})
    local totals = quantities(row)
    check(totals.Keep, 6, "project units")
    check(totals.Bank, 7, "order units")
    check(totals.Vendor, 4, "unfunded storage leaves surplus for vendor")
    check(row.split, true, "three destinations mark the stack as split")
    check(row.letter, "B", "order has priority")
    runs = runs + 1
end)
check(runs, 6, "every claim order exercised")
check(baseline.verdict, "Vendor", "resolving proposals preserves the economic observation")
check(baseline.allocations, nil, "base row remains reusable")
check(project.units, 6, "project claim remains reusable")

local scarce = quantities(bs.ResolveStack(base(9), {project, order}))
check(scarce.Bank, 7, "explicit order wins scarcity")
check(scarce.Keep, 2, "project claims only the remaining physical units")
local locked = quantities(bs.ResolveStack(base(9), {project, order, claim("quest", "Keep", nil, "Active quest")}))
check(locked.Keep, 9, "a current quest protects its stack")
local manual = quantities(bs.ResolveStack(base(9), {claim("manualKeep", "Keep", nil, "User keep"), order}))
check(manual.Keep, 9, "manual Keep protects its stack")
local released = quantities(bs.ResolveStack(base(17), {project, storage, claim("release", "Vendor", nil, "User release")}))
check(released.Vendor, 17, "release frees automatic reserves")
local excluded = quantities(bs.ResolveStack(base(17), {claim("release", "Vendor", nil, "User release"),
    claim("excluded", "Keep", nil, "Excluded from mail")}))
check(excluded.Keep, 17, "explicit alt-mail exclusion survives release")
local empty = quantities(bs.ResolveStack(base(17), {}))
check(empty.Vendor, 17, "absence of demand creates no storage claim")

-- Two otherwise identical forecasts with different destinations cannot be
-- allowed to change the winner when the roster's iteration order changes.
local first = claim("transfer", "Send to alt", 1, "Artisan A")
local second = claim("transfer", "Send to alt", 1, "Artisan B")
first.recipient = {guid="Player-42-2", name="Artisan A"}
second.recipient = {guid="Player-42-3", name="Artisan B"}
local winner = bs.ResolveStack(base(1), {first, second}).allocations[1].claim.source
check(bs.ResolveStack(base(1), {second, first}).allocations[1].claim.source, winner,
    "equal-priority recipient selection is stable")
print("Allocator priorities, six input permutations, tie-breaking, input reuse and unit conservation passed.")
