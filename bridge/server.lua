Bridge = {}

if Config.Framework == 'esx' then
    Config.VehiclesTable = 'owned_vehicles'
    Config.OwnerColumn   = 'owner'
    Config.StoredColumn  = 'stored'
    Config.ParkingColumn = 'parking'
else
    Config.VehiclesTable = 'player_vehicles'
    Config.OwnerColumn   = 'citizenid'
    Config.StoredColumn  = 'state'
    Config.ParkingColumn = 'garage'
end

local _ESX, _QB

if Config.Framework == 'esx' then
    if Config.ESXMode == 'old' then
        TriggerEvent('esx:getSharedObject', function(obj) _ESX = obj end)
    else
        _ESX = exports['es_extended']:getSharedObject()
    end
else
    _QB = exports['qb-core']:GetCoreObject()
end

function Bridge.RegisterCallback(name, cb)
    if Config.Framework == 'esx' then
        _ESX.RegisterServerCallback(name, function(source, callback, ...) cb(source, callback, ...) end)
    else
        _QB.Functions.CreateCallback(name, function(source, callback, ...) cb(source, callback, ...) end)
    end
end

function Bridge.GetIdentifier(source)
    if Config.Framework == 'esx' then
        local p = _ESX.GetPlayerFromId(source)
        return p and p.identifier or nil
    else
        local p = _QB.Functions.GetPlayer(source)
        return p and p.PlayerData.citizenid or nil
    end
end

function Bridge.GetJob(source)
    if Config.Framework == 'esx' then
        local p = _ESX.GetPlayerFromId(source)
        return p and p.job.name or 'unemployed'
    else
        local p = _QB.Functions.GetPlayer(source)
        return p and p.PlayerData.job.name or 'unemployed'
    end
end

function Bridge.GetMoney(source)
    if Config.Framework == 'esx' then
        local p = _ESX.GetPlayerFromId(source)
        return p and p.getMoney() or 0
    else
        local p = _QB.Functions.GetPlayer(source)
        return p and p.Functions.GetMoney('cash') or 0
    end
end

function Bridge.RemoveMoney(source, amount)
    if Config.Framework == 'esx' then
        local p = _ESX.GetPlayerFromId(source)
        if p then p.removeMoney(amount) end
    else
        local p = _QB.Functions.GetPlayer(source)
        if p then p.Functions.RemoveMoney('cash', amount) end
    end
end

function Bridge.NotifyPlayer(source, msg, notifyType)
    if Config.Framework == 'esx' then
        TriggerClientEvent('esx:showNotification', source, msg)
    elseif Config.Framework == 'qbox' then
        TriggerClientEvent('ox_lib:notify', source, { description = msg, type = notifyType or 'inform' })
    else
        TriggerClientEvent('QBCore:Notify', source, msg, notifyType or 'primary')
    end
end
