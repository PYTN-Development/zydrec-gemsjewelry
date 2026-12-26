local playerStateCheckEnabled = true

local blockedPlayerStateKeys = {
    'dead',
    'isDead',
    'laststand',
    'inlaststand',
    'inLaststand',
    'cuffed',
    'isCuffed',
    'handcuffed',
    'isHandcuffed',
    'escorted',
    'isEscorted',
}

-- Loads the player animation dictionary with a timeout to avoid stuck threads.
local function loadAnimDict(dict)
    if HasAnimDictLoaded(dict) then return true end

    RequestAnimDict(dict)

    local deadline = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > deadline then return false end
        Wait(10)
    end

    return true
end

-- Calculates where the player should stand and face before playing the smash animation.
local function getStandPosition(cabinet)
    local heading = cabinet.coords.w
    local isShelf = cabinet.model:find('displayshelf', 1, true) ~= nil
    local offsetHeading = isShelf and (heading + 90.0) % 360.0 or heading
    local radians = math.rad(offsetHeading)
    local standZ = isShelf and (cabinet.coords.z - 1.0979) or cabinet.coords.z

    return vec3(
        cabinet.coords.x - math.sin(radians) * 0.9,
        cabinet.coords.y + math.cos(radians) * 0.9,
        standZ
    ), (offsetHeading + 180.0) % 360.0
end

-- Checks local state bags used by framework for blocked interaction states.
local function hasBlockedStateBag()
    local state = LocalPlayer and LocalPlayer.state
    if not state then return false end

    for _, key in ipairs(blockedPlayerStateKeys) do
        if state[key] == true then
            return true
        end
    end

    return false
end

-- Prevents obvious invalid player states from starting local animation playback.
local function canStartAnimation(ped)
    if not playerStateCheckEnabled then return true end

    -- These native checks keep obvious invalid states from starting the visual animation.
    if IsEntityDead(ped) then return false end
    if IsPedCuffed(ped) then return false end
    if hasBlockedStateBag() then return false end

    return true
end

-- Shared squared-distance helper for movement tolerance checks.
local function distanceSquared(a, b)
    local dx = a.x - b.x
    local dy = a.y - b.y
    local dz = a.z - b.z

    return dx * dx + dy * dy + dz * dz
end

-- Returns the shortest heading difference in degrees.
local function getHeadingDifference(a, b)
    return math.abs(((a - b + 180.0) % 360.0) - 180.0)
end

-- Smoothly aligns the player instead of teleporting them, preventing the camera snap at animation start.
local function alignPedForAnimation(ped, standPosition, faceHeading)
    local currentCoords = GetEntityCoords(ped)

    if distanceSquared(currentCoords, standPosition) > 0.12 ^ 2 then
        TaskGoStraightToCoord(
            ped,
            standPosition.x,
            standPosition.y,
            standPosition.z,
            1.25,
            1750,
            faceHeading,
            0.08
        )

        local moveDeadline = GetGameTimer() + 1750
        while GetGameTimer() < moveDeadline do
            if distanceSquared(GetEntityCoords(ped), standPosition) <= 0.16 ^ 2 then break end
            Wait(0)
        end

        ClearPedTasks(ped)
    end

    if getHeadingDifference(GetEntityHeading(ped), faceHeading) > 5.0 then
        TaskAchieveHeading(ped, faceHeading, 600)

        local turnDeadline = GetGameTimer() + 600
        while GetGameTimer() < turnDeadline do
            if getHeadingDifference(GetEntityHeading(ped), faceHeading) <= 5.0 then break end
            Wait(0)
        end

        ClearPedTasks(ped)
    end
end

-- Tells the server that a pending animation request could not be started locally.
local function failAnimatedSmash(id, requestId)
    if not requestId then return end

    TriggerServerEvent('zydrec-robbery-lib:server:failAnimatedSmash', id, requestId)
end

-- Tells the server that the local animation flow completed.
local function finishAnimatedSmash(id, requestId)
    if not requestId then return end

    TriggerServerEvent('zydrec-robbery-lib:server:finishAnimatedSmash', id, requestId)
end

-- Plays only the local player animation. The actual smash still has to be accepted server-side.
local function playSmashAnimation(id, requestId)
    local cabinet = Cabinets.get(id)
    if not cabinet then
        failAnimatedSmash(id, requestId)
        return false
    end

    local ped = PlayerPedId()
    if not canStartAnimation(ped) then
        failAnimatedSmash(id, requestId)
        return false
    end

    local smashAnimClip = cabinet.model:find('displayshelf', 1, true) and 'smash_case_f' or 'smash_case'

    CreateThread(function()
        if not loadAnimDict('missheist_jewel') then
            failAnimatedSmash(id, requestId)
            return
        end

        local standPosition, faceHeading = getStandPosition(cabinet)
        alignPedForAnimation(ped, standPosition, faceHeading)

        local animationDuration = math.floor(GetAnimDuration('missheist_jewel', smashAnimClip) * 1000)
        if animationDuration <= 0 then animationDuration = 3000 end

        TaskPlayAnim(ped, 'missheist_jewel', smashAnimClip, 8.0, -8.0, animationDuration, 0, 0.0, false, false, false)

        -- Request the authoritative smash near the hit moment instead of at animation start.
        local hitDelay = 350
        local startTime = GetGameTimer()
        local requestedSmash = false

        while GetGameTimer() - startTime < animationDuration do
            if not requestedSmash and GetGameTimer() - startTime >= hitDelay then
                TriggerServerEvent('zydrec-robbery-lib:server:requestSmash', id, requestId)
                requestedSmash = true
            end

            Wait(0)
        end

        ClearPedTasksImmediately(ped)
        RemoveAnimDict('missheist_jewel')
        finishAnimatedSmash(id, requestId)
    end)

    return true
end

-- Global module table used by client/main.lua after the server approves animation start.
JewelryCaseAnimation = {
    playSmash = playSmashAnimation,
    setPlayerStateCheckEnabled = function(enabled)
        playerStateCheckEnabled = enabled == true
    end,
}
