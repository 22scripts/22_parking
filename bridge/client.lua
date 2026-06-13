Bridge = {}

local PlayerData = {}
local _ESX, _QB

if Config.Framework == 'esx' then
    if Config.ESXMode == 'old' then
        TriggerEvent('esx:getSharedObject', function(obj) _ESX = obj end)
    else
        _ESX = exports['es_extended']:getSharedObject()
    end

    CreateThread(function()
        while _ESX == nil do Wait(50) end
        local data = _ESX.GetPlayerData()
        while not data or not data.job do Wait(50); data = _ESX.GetPlayerData() end
        PlayerData = data
    end)

    RegisterNetEvent('esx:playerLoaded')
    AddEventHandler('esx:playerLoaded', function(data) PlayerData = data end)
    AddEventHandler('esx:setJob',       function(job)  PlayerData.job = job end)
else
    _QB = exports['qb-core']:GetCoreObject()

    CreateThread(function() PlayerData = _QB.Functions.GetPlayerData() or {} end)
    AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
        PlayerData = _QB.Functions.GetPlayerData() or {}
    end)
    AddEventHandler('QBCore:Client:OnJobUpdate', function(job)
        PlayerData.job = job
    end)
end

function Bridge.GetJobName()
    return PlayerData.job and PlayerData.job.name or 'unemployed'
end

function Bridge.Notify(msg, notifyType)
    if Config.Framework == 'esx' then
        _ESX.ShowNotification(msg)
    elseif Config.Framework == 'qbox' then
        exports.ox_lib:notify({ description = msg, type = notifyType or 'inform' })
    else
        _QB.Functions.Notify(msg, notifyType or 'primary')
    end
end

function Bridge.ShowHelpNotification(msg)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandDisplayHelp(0, false, true, -1)
end

function Bridge.TriggerCallback(name, cb, ...)
    if Config.Framework == 'esx' then
        _ESX.TriggerServerCallback(name, cb, ...)
    else
        _QB.Functions.TriggerCallback(name, cb, ...)
    end
end

-- Vehicle properties
function Bridge.GetVehicleProperties(vehicle)
    if Config.Framework == 'esx' then
        return _ESX.Game.GetVehicleProperties(vehicle)
    else
        local colorPrimary, colorSecondary = GetVehicleColours(vehicle)
        local pearlescentColor, wheelColor = GetVehicleExtraColours(vehicle)
        local mods = {}
        for i = 0, 49 do mods[tostring(i)] = GetVehicleMod(vehicle, i) end
        return {
            model            = GetEntityModel(vehicle),
            plate            = string.gsub(GetVehicleNumberPlateText(vehicle), '%s+', ''),
            plateIndex       = GetVehicleNumberPlateTextIndex(vehicle),
            bodyHealth       = math.floor(GetVehicleBodyHealth(vehicle) + 0.5),
            engineHealth     = math.floor(GetVehicleEngineHealth(vehicle) + 0.5),
            fuelLevel        = math.floor(GetVehicleFuelLevel(vehicle) + 0.5),
            dirtLevel        = math.floor(GetVehicleDirtLevel(vehicle) + 0.5),
            color1           = colorPrimary,
            color2           = colorSecondary,
            pearlescentColor = pearlescentColor,
            wheelColor       = wheelColor,
            wheels           = GetVehicleWheelType(vehicle),
            windowTint       = GetVehicleWindowTint(vehicle),
            livery           = GetVehicleLivery(vehicle),
            mods             = mods,
        }
    end
end

function Bridge.SetVehicleProperties(vehicle, props)
    if not DoesEntityExist(vehicle) then return end
    if Config.Framework == 'esx' then
        _ESX.Game.SetVehicleProperties(vehicle, props)
    else
        SetVehicleModKit(vehicle, 0)
        if props.plate            then SetVehicleNumberPlateText(vehicle, props.plate) end
        if props.plateIndex       then SetVehicleNumberPlateTextIndex(vehicle, props.plateIndex) end
        if props.color1           then SetVehicleColours(vehicle, props.color1, props.color2 or 0) end
        if props.pearlescentColor then SetVehicleExtraColours(vehicle, props.pearlescentColor, props.wheelColor or 0) end
        if props.wheels           then SetVehicleWheelType(vehicle, props.wheels) end
        if props.windowTint       then SetVehicleWindowTint(vehicle, props.windowTint) end
        if props.livery           then SetVehicleLivery(vehicle, props.livery) end
        if props.mods then
            for i = 0, 49 do
                local v = props.mods[tostring(i)] or props.mods[i]
                if v and v >= 0 then SetVehicleMod(vehicle, i, v, false) end
            end
        end
    end
end

function Bridge.SpawnVehicle(model, coords, heading, cb)
    if Config.Framework == 'esx' then
        _ESX.Game.SpawnVehicle(model, coords, heading, cb)
    else
        local hash = type(model) == 'string' and GetHashKey(model) or model
        RequestModel(hash)
        while not HasModelLoaded(hash) do Wait(0) end
        local vehicle = CreateVehicle(hash, coords.x, coords.y, coords.z, heading, true, false)
        SetModelAsNoLongerNeeded(hash)
        cb(vehicle)
    end
end

function Bridge.DeleteVehicle(vehicle)
    if Config.Framework == 'esx' then
        _ESX.Game.DeleteVehicle(vehicle)
    else
        SetEntityAsMissionEntity(vehicle, true, true)
        DeleteVehicle(vehicle)
        SetEntityAsNoLongerNeeded(vehicle)
    end
end
