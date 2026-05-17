local function hasAccessToVehicle(identifier, plate)
    local result = MySQL.query.await(
        'SELECT ' .. Config.OwnerColumn .. ' FROM ' .. Config.VehiclesTable .. ' WHERE plate = ?',
        {plate}
    )
    return result and result[1] and result[1][Config.OwnerColumn] == identifier
end

Bridge.RegisterCallback('parking:depositVehicle', function(source, cb, vehicleProps, parkingId, engineHealth, wheelHealth)
    local identifier  = Bridge.GetIdentifier(source)
    local allowStolen = Config.Parkings[parkingId].allowStolen or false

    if not allowStolen and not hasAccessToVehicle(identifier, vehicleProps.plate) then
        Bridge.NotifyPlayer(source, 'Vous n\'avez pas les clés de ce véhicule', 'error')
        cb(false)
        return
    end

    if Bridge.GetMoney(source) < Config.Parkings[parkingId].price.deposit then
        Bridge.NotifyPlayer(source, 'Vous n\'avez pas assez d\'argent', 'error')
        cb(false)
        return
    end

    Bridge.RemoveMoney(source, Config.Parkings[parkingId].price.deposit)

    local vehicleData = { vehicle = vehicleProps, engine_health = engineHealth, wheel_health = wheelHealth }

    if allowStolen then
        local existing = MySQL.query.await(
            'SELECT * FROM ' .. Config.VehiclesTable .. ' WHERE plate = ?',
            {vehicleProps.plate}
        )
        if existing and existing[1] and (not existing[1][Config.OwnerColumn] or existing[1][Config.OwnerColumn] == identifier) then
            MySQL.update(
                'UPDATE ' .. Config.VehiclesTable .. ' SET ' .. Config.StoredColumn .. ' = ?, ' .. Config.ParkingColumn .. ' = ?, vehicle = ? WHERE plate = ?',
                {1, 'parking_' .. parkingId, json.encode(vehicleData), vehicleProps.plate},
                function() cb(true) end
            )
        else
            MySQL.query.await('DELETE FROM parking_vehicles WHERE plate = ? AND parking_id = ?', {vehicleProps.plate, parkingId})
            MySQL.insert(
                'INSERT INTO parking_vehicles (plate, vehicle, parking_id, engine_health, wheel_health_1, wheel_health_2, wheel_health_3, wheel_health_4) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
                {
                    vehicleProps.plate, json.encode(vehicleProps), parkingId,
                    engineHealth or 1000.0,
                    wheelHealth and wheelHealth[1] or 1000.0,
                    wheelHealth and wheelHealth[2] or 1000.0,
                    wheelHealth and wheelHealth[3] or 1000.0,
                    wheelHealth and wheelHealth[4] or 1000.0
                },
                function() cb(true) end
            )
        end
    else
        MySQL.update(
            'UPDATE ' .. Config.VehiclesTable .. ' SET ' .. Config.StoredColumn .. ' = ?, ' .. Config.ParkingColumn .. ' = ?, vehicle = ? WHERE plate = ?',
            {1, 'parking_' .. parkingId, json.encode(vehicleData), vehicleProps.plate},
            function() cb(true) end
        )
    end
end)

Bridge.RegisterCallback('parking:getVehicles', function(source, cb, parkingId)
    local identifier  = Bridge.GetIdentifier(source)
    local allowStolen = Config.Parkings[parkingId].allowStolen or false

    if allowStolen then
        local owned  = MySQL.query.await(
            'SELECT * FROM ' .. Config.VehiclesTable .. ' WHERE ' .. Config.ParkingColumn .. ' = ? AND ' .. Config.OwnerColumn .. ' = ?',
            {'parking_' .. parkingId, identifier}
        ) or {}
        local stolen = MySQL.query.await(
            'SELECT plate, vehicle FROM parking_vehicles WHERE parking_id = ?',
            {parkingId}
        ) or {}
        local result = {}
        for _, v in ipairs(owned)  do table.insert(result, v) end
        for _, s in ipairs(stolen) do table.insert(result, s) end
        cb(result)
    else
        local vehicles = MySQL.query.await(
            'SELECT * FROM ' .. Config.VehiclesTable .. ' WHERE ' .. Config.ParkingColumn .. ' = ? AND ' .. Config.OwnerColumn .. ' = ?',
            {'parking_' .. parkingId, identifier}
        ) or {}
        cb(vehicles)
    end
end)

RegisterNetEvent('parking:retrieveVehicle')
AddEventHandler('parking:retrieveVehicle', function(plate, parkingId)
    local source     = source
    local identifier = Bridge.GetIdentifier(source)

    if Bridge.GetMoney(source) < Config.Parkings[parkingId].price.retrieve then
        Bridge.NotifyPlayer(source, 'Vous n\'avez pas assez d\'argent', 'error')
        return
    end

    local allowStolen = Config.Parkings[parkingId].allowStolen or false
    local vehicle     = MySQL.query.await(
        'SELECT * FROM ' .. Config.VehiclesTable .. ' WHERE plate = ? AND ' .. Config.ParkingColumn .. ' = ?',
        {plate, 'parking_' .. parkingId}
    )

    if vehicle and vehicle[1] then
        if not allowStolen then
            if not hasAccessToVehicle(identifier, vehicle[1].plate) then
                Bridge.NotifyPlayer(source, 'Vous n\'avez pas les clés de ce véhicule', 'error')
                return
            end
        else
            if vehicle[1][Config.OwnerColumn] and vehicle[1][Config.OwnerColumn] ~= identifier then
                Bridge.NotifyPlayer(source, 'Ce véhicule appartient à quelqu\'un d\'autre', 'error')
                return
            end
        end

        Bridge.RemoveMoney(source, Config.Parkings[parkingId].price.retrieve)

        local vehicleData = json.decode(vehicle[1].vehicle)
        local vehicleProps = vehicleData.vehicle
        local engineHealth = vehicleData.engine_health or 1000.0
        local wheelHealth  = vehicleData.wheel_health  or {1000.0, 1000.0, 1000.0, 1000.0}

        if allowStolen and not vehicle[1][Config.OwnerColumn] then
            MySQL.update.await(
                'UPDATE ' .. Config.VehiclesTable .. ' SET ' .. Config.StoredColumn .. ' = ?, ' .. Config.ParkingColumn .. ' = NULL, vehicle = ?, ' .. Config.OwnerColumn .. ' = ? WHERE plate = ?',
                {0, json.encode(vehicleProps), identifier, plate}
            )
        else
            MySQL.update.await(
                'UPDATE ' .. Config.VehiclesTable .. ' SET ' .. Config.StoredColumn .. ' = ?, ' .. Config.ParkingColumn .. ' = NULL, vehicle = ? WHERE plate = ?',
                {0, json.encode(vehicleProps), plate}
            )
        end

        TriggerClientEvent('parking:spawnVehicle', source, vehicleProps, engineHealth, wheelHealth)
    else
        if not allowStolen then
            Bridge.NotifyPlayer(source, 'Véhicule introuvable', 'error')
            return
        end

        local stolen = MySQL.query.await(
            'SELECT * FROM parking_vehicles WHERE plate = ? AND parking_id = ?',
            {plate, parkingId}
        )
        if not stolen or not stolen[1] then
            Bridge.NotifyPlayer(source, 'Véhicule introuvable', 'error')
            return
        end

        Bridge.RemoveMoney(source, Config.Parkings[parkingId].price.retrieve)

        local vehicleProps = json.decode(stolen[1].vehicle)
        local engineHealth = tonumber(stolen[1].engine_health)  or 1000.0
        local wheelHealth  = {
            tonumber(stolen[1].wheel_health_1) or 1000.0,
            tonumber(stolen[1].wheel_health_2) or 1000.0,
            tonumber(stolen[1].wheel_health_3) or 1000.0,
            tonumber(stolen[1].wheel_health_4) or 1000.0,
        }

        MySQL.query.await('DELETE FROM parking_vehicles WHERE id = ?', {stolen[1].id})
        TriggerClientEvent('parking:spawnVehicle', source, vehicleProps, engineHealth, wheelHealth)
    end
end)

Bridge.RegisterCallback('parking:getJobVehicles', function(source, cb, parkingId)
    local jobName = Bridge.GetJob(source)

    if Config.Parkings[parkingId].job ~= nil and Config.Parkings[parkingId].job ~= jobName then
        cb({})
        return
    end

    local vehicles = MySQL.query.await(
        'SELECT * FROM ' .. Config.VehiclesTable .. ' WHERE job = ? AND ' .. Config.ParkingColumn .. ' = ? AND ' .. Config.StoredColumn .. ' = 1',
        {jobName, 'parking_' .. parkingId}
    ) or {}
    cb(vehicles)
end)

RegisterNetEvent('parking:retrieveJobVehicle')
AddEventHandler('parking:retrieveJobVehicle', function(plate, parkingId)
    local source  = source
    local jobName = Bridge.GetJob(source)

    if Config.Parkings[parkingId].job ~= nil and Config.Parkings[parkingId].job ~= jobName then
        Bridge.NotifyPlayer(source, 'Vous n\'avez pas accès à ce parking', 'error')
        return
    end

    if Bridge.GetMoney(source) < Config.Parkings[parkingId].price.retrieve then
        Bridge.NotifyPlayer(source, 'Vous n\'avez pas assez d\'argent', 'error')
        return
    end

    local vehicle = MySQL.query.await(
        'SELECT * FROM ' .. Config.VehiclesTable .. ' WHERE plate = ? AND job = ? AND ' .. Config.ParkingColumn .. ' = ?',
        {plate, jobName, 'parking_' .. parkingId}
    )

    if not vehicle or not vehicle[1] then
        Bridge.NotifyPlayer(source, 'Véhicule introuvable', 'error')
        return
    end

    Bridge.RemoveMoney(source, Config.Parkings[parkingId].price.retrieve)

    local vehicleData  = json.decode(vehicle[1].vehicle)
    local vehicleProps = vehicleData.vehicle or vehicleData

    MySQL.update.await(
        'UPDATE ' .. Config.VehiclesTable .. ' SET ' .. Config.StoredColumn .. ' = ?, ' .. Config.ParkingColumn .. ' = NULL WHERE plate = ?',
        {0, plate}
    )

    TriggerClientEvent('parking:spawnJobVehicle', source, vehicleProps)
end)

Bridge.RegisterCallback('parking:depositJobVehicle', function(source, cb, vehicleProps, parkingId)
    local jobName = Bridge.GetJob(source)

    if Config.Parkings[parkingId].job ~= nil and Config.Parkings[parkingId].job ~= jobName then
        Bridge.NotifyPlayer(source, 'Vous n\'avez pas accès à ce parking', 'error')
        cb(false)
        return
    end

    local vehicle = MySQL.query.await(
        'SELECT * FROM ' .. Config.VehiclesTable .. ' WHERE plate = ? AND job = ?',
        {vehicleProps.plate, jobName}
    )
    if not vehicle or not vehicle[1] then
        Bridge.NotifyPlayer(source, 'Ce véhicule n\'appartient pas à votre service', 'error')
        cb(false)
        return
    end

    if Bridge.GetMoney(source) < Config.Parkings[parkingId].price.deposit then
        Bridge.NotifyPlayer(source, 'Vous n\'avez pas assez d\'argent', 'error')
        cb(false)
        return
    end

    Bridge.RemoveMoney(source, Config.Parkings[parkingId].price.deposit)

    MySQL.update(
        'UPDATE ' .. Config.VehiclesTable .. ' SET ' .. Config.StoredColumn .. ' = ?, ' .. Config.ParkingColumn .. ' = ?, vehicle = ? WHERE plate = ? AND job = ?',
        {1, 'parking_' .. parkingId, json.encode(vehicleProps), vehicleProps.plate, jobName},
        function() cb(true) end
    )
end)
