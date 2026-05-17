local CurrentActionData      = {}
local HasAlreadyEnteredMarker = false
local CurrentAction          = nil
local nearMarker             = false

-- Blips
CreateThread(function()
    -- Attendre que les données job soient chargées
    while Bridge.GetJobName() == 'unemployed' do Wait(500) end

    for _, v in pairs(Config.Parkings) do
        if v.job == nil or v.job == Bridge.GetJobName() then
            local blip       = AddBlipForCoord(v.depositPoint)
            local blipSprite = (v.type == "boat") and 356 or 357
            SetBlipSprite(blip, blipSprite)
            SetBlipDisplay(blip, 4)
            SetBlipScale(blip, 0.6)
            SetBlipColour(blip, 3)
            SetBlipAsShortRange(blip, true)
            BeginTextCommandSetBlipName("STRING")
            AddTextComponentString(v.name)
            EndTextCommandSetBlipName(blip)
        end
    end
end)

-- Détection de proximité (low-freq)
CreateThread(function()
    while true do
        local playerCoords = GetEntityCoords(PlayerPedId())
        local isNear       = false
        for _, v in pairs(Config.Parkings) do
            if #(playerCoords - v.retrievePoint) < 30.0 or #(playerCoords - v.depositPoint) < 30.0 then
                isNear = true; break
            end
        end
        nearMarker = isNear
        Wait(nearMarker and 500 or 1000)
    end
end)

-- Boucle principale markers + interaction
CreateThread(function()
    while true do
        if nearMarker then
            local playerPed    = PlayerPedId()
            local playerCoords = GetEntityCoords(playerPed)
            local isInVehicle  = IsPedInAnyVehicle(playerPed, false)
            local isInMarkerZone  = false
            local currentZone     = nil
            local currentParkingId = nil

            for k, v in pairs(Config.Parkings) do
                if v.job == nil or v.job == Bridge.GetJobName() then
                    local retrieveSize = (v.type == "boat") and 2.0 or 1.5
                    local interactDist = (v.type == "boat") and 3.0 or 2.0
                    local distRetrieve = #(playerCoords - v.retrievePoint)

                    if distRetrieve < 5.0 then
                        DrawMarker(25, v.retrievePoint.x, v.retrievePoint.y, v.retrievePoint.z - 0.98,
                            0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                            retrieveSize, retrieveSize, retrieveSize, 255, 0, 0, 100,
                            false, true, 2, false, nil, nil, false)
                        if distRetrieve < interactDist then
                            isInMarkerZone = true; currentZone = 'retrieve'; currentParkingId = k
                        end
                    end

                    if isInVehicle then
                        local distDeposit  = #(playerCoords - v.depositPoint)
                        local markerType   = (v.type == "boat") and 35 or 36
                        local markerSize   = (v.type == "boat") and 2.0 or 1.0
                        if distDeposit < 30.0 then
                            DrawMarker(markerType, v.depositPoint.x, v.depositPoint.y, v.depositPoint.z,
                                0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                                markerSize, markerSize, markerSize, 0, 255, 0, 100,
                                false, true, 2, false, nil, nil, false)
                            if distDeposit < interactDist then
                                isInMarkerZone = true; currentZone = 'deposit'; currentParkingId = k
                            end
                        end
                    end
                end
            end

            if isInMarkerZone and not HasAlreadyEnteredMarker then
                HasAlreadyEnteredMarker = true
                CurrentAction           = currentZone
                CurrentActionData       = { parkingId = currentParkingId }
                local vehicleType       = Config.Parkings[currentParkingId].type == "boat" and "bateau" or "véhicule"
                Bridge.ShowHelpNotification('Appuyez sur ~INPUT_CONTEXT~ pour ' .. (currentZone == 'deposit' and 'déposer' or 'retirer') .. ' un ' .. vehicleType)
            end

            if not isInMarkerZone and HasAlreadyEnteredMarker then
                HasAlreadyEnteredMarker = false
                CurrentAction           = nil
                RageUI.CloseAll()
            end

            if CurrentAction and IsControlJustReleased(0, 38) then
                if CurrentAction == 'deposit' then
                    DepositVehicle(CurrentActionData.parkingId)
                elseif CurrentAction == 'retrieve' then
                    OpenRetrieveMenu(CurrentActionData.parkingId)
                end
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

RMenu.Add('parking', 'main', RageUI.CreateMenu("Parking", "Liste des véhicules"))

function DepositVehicle(parkingId)
    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
    if vehicle == 0 then
        Bridge.Notify('Vous devez être dans un véhicule', 'error')
        return
    end

    if Config.Parkings[parkingId].job ~= nil and Config.Parkings[parkingId].job ~= Bridge.GetJobName() then
        Bridge.Notify('Vous n\'avez pas accès à ce parking', 'error')
        return
    end

    local vehicleClass    = GetVehicleClass(vehicle)
    local vehicleModel    = GetEntityModel(vehicle)
    local vehicleModelName = GetDisplayNameFromVehicleModel(vehicleModel):lower()
    local isParkingForBoats = Config.Parkings[parkingId].type == "boat"

    if isParkingForBoats then
        local isBoat = (vehicleClass == 14)
        if not isBoat then
            for _, model in ipairs(Config.BoatModels) do
                if vehicleModelName == model then isBoat = true; break end
            end
        end
        if not isBoat then
            Bridge.Notify('Vous ne pouvez déposer que des bateaux dans ce parking', 'error')
            return
        end
    elseif vehicleClass == 14 then
        Bridge.Notify('Vous ne pouvez pas déposer de bateau dans ce parking', 'error')
        return
    end

    local vehicleProps  = Bridge.GetVehicleProperties(vehicle)
    local engineHealth  = GetVehicleEngineHealth(vehicle)
    local wheelHealth   = {
        GetVehicleWheelHealth(vehicle, 0),
        GetVehicleWheelHealth(vehicle, 1),
        GetVehicleWheelHealth(vehicle, 2),
        GetVehicleWheelHealth(vehicle, 3)
    }

    if Config.Parkings[parkingId].job ~= nil then
        Bridge.TriggerCallback('parking:depositJobVehicle', function(success)
            if success then
                TriggerEvent('ox_inventory:clearVehicle', vehicle)
                SetVehicleHasBeenOwnedByPlayer(vehicle, false)
                SetEntityAsMissionEntity(vehicle, true, true)
                Wait(100)
                Bridge.DeleteVehicle(vehicle)
                Bridge.Notify('Véhicule de service déposé pour ' .. Config.Parkings[parkingId].price.deposit .. '$', 'success')
            end
        end, vehicleProps, parkingId)
    else
        Bridge.TriggerCallback('parking:depositVehicle', function(success)
            if success then
                TriggerEvent('ox_inventory:clearVehicle', vehicle)
                SetVehicleHasBeenOwnedByPlayer(vehicle, false)
                SetEntityAsMissionEntity(vehicle, true, true)
                Wait(100)
                Bridge.DeleteVehicle(vehicle)
                Bridge.Notify('Véhicule déposé pour ' .. Config.Parkings[parkingId].price.deposit .. '$', 'success')
            end
        end, vehicleProps, parkingId, engineHealth, wheelHealth)
    end
end

function OpenRetrieveMenu(parkingId)
    if Config.Parkings[parkingId].job ~= nil and Config.Parkings[parkingId].job ~= Bridge.GetJobName() then
        Bridge.Notify('Vous n\'avez pas accès à ce parking', 'error')
        return
    end

    local vehicles      = nil
    local isBoatParking = Config.Parkings[parkingId].type == "boat"

    if Config.Parkings[parkingId].job ~= nil then
        Bridge.TriggerCallback('parking:getJobVehicles', function(result)
            if isBoatParking and result then
                local boatVehicles = {}
                for _, v in pairs(result) do
                    local vehicleData    = json.decode(v.vehicle)
                    local actualData     = vehicleData.vehicle or vehicleData
                    local isBoat         = false

                    if actualData.model then
                        local modelName = GetDisplayNameFromVehicleModel(actualData.model):lower()
                        for _, boatModel in ipairs(Config.BoatModels) do
                            if modelName == boatModel then isBoat = true; break end
                        end

                        if not isBoat then
                            RequestModel(actualData.model)
                            local timeout = 0
                            while not HasModelLoaded(actualData.model) and timeout < 100 do
                                Wait(10); timeout = timeout + 1
                            end
                            if HasModelLoaded(actualData.model) then
                                local dummy = CreateVehicle(actualData.model, 0, 0, 0, 0, false, false)
                                if DoesEntityExist(dummy) then
                                    isBoat = (GetVehicleClass(dummy) == 14)
                                    DeleteEntity(dummy)
                                end
                            end
                            SetModelAsNoLongerNeeded(actualData.model)
                        end
                    end

                    if isBoat then table.insert(boatVehicles, v) end
                end
                vehicles = boatVehicles
            else
                vehicles = result
            end
        end, parkingId)
    else
        Bridge.TriggerCallback('parking:getVehicles', function(result)
            vehicles = result
        end, parkingId)
    end

    RageUI.Visible(RMenu:Get('parking', 'main'), true)

    CreateThread(function()
        while true do
            Wait(1)
            RageUI.IsVisible(RMenu:Get('parking', 'main'), function()
                if vehicles and #vehicles > 0 then
                    for _, v in pairs(vehicles) do
                        local vehicleData = json.decode(v.vehicle)
                        local actualData  = vehicleData.vehicle or vehicleData
                        local vehicleName = GetDisplayNameFromVehicleModel(actualData.model)

                        RageUI.Button(vehicleName .. ' [' .. v.plate .. ']', "Appuyez pour récupérer le véhicule", {}, true, {
                            onSelected = function()
                                if Config.Parkings[parkingId].job ~= nil then
                                    TriggerServerEvent('parking:retrieveJobVehicle', v.plate, parkingId)
                                else
                                    TriggerServerEvent('parking:retrieveVehicle', v.plate, parkingId)
                                end
                                RageUI.CloseAll()
                            end
                        })
                    end
                else
                    RageUI.Button("Aucun véhicule dans ce parking", nil, {}, true, {})
                end
            end)

            if not RageUI.Visible(RMenu:Get('parking', 'main')) then
                vehicles = nil; break
            end
        end
    end)
end

RegisterNetEvent('parking:spawnVehicle')
AddEventHandler('parking:spawnVehicle', function(vehicleData, engineHealth, wheelHealth)
    if not vehicleData or not vehicleData.model then return end
    if not CurrentActionData or not CurrentActionData.parkingId then return end

    local parking       = Config.Parkings[CurrentActionData.parkingId]
    local isBoatParking = parking.type == "boat"
    local spawnCoords   = isBoatParking
        and vector3(parking.spawnPoint.coords.x, parking.spawnPoint.coords.y, parking.spawnPoint.coords.z + 0.5)
        or  parking.spawnPoint.coords

    Bridge.SpawnVehicle(vehicleData.model, spawnCoords, parking.spawnPoint.heading, function(vehicle)
        if not DoesEntityExist(vehicle) then
            Bridge.Notify('Erreur lors de la récupération du véhicule', 'error')
            return
        end
        Bridge.SetVehicleProperties(vehicle, vehicleData)
        SetVehicleEngineHealth(vehicle, engineHealth)
        for i = 1, 4 do SetVehicleWheelHealth(vehicle, i - 1, wheelHealth[i]) end
        SetVehicleFixed(vehicle)
        SetVehicleDeformationFixed(vehicle)
        if isBoatParking then
            SetBoatAnchor(vehicle, false)
            SetVehicleOnGroundProperly(vehicle)
        end
        TaskWarpPedIntoVehicle(PlayerPedId(), vehicle, -1)
        SetVehicleEngineOn(vehicle, true, true, false)
        local vehicleType = isBoatParking and "Bateau" or "Véhicule"
        Bridge.Notify(vehicleType .. ' récupéré pour ' .. parking.price.retrieve .. '$', 'success')
    end)
end)

RegisterNetEvent('parking:spawnJobVehicle')
AddEventHandler('parking:spawnJobVehicle', function(vehicleData)
    if not vehicleData or not vehicleData.model then return end
    if not CurrentActionData or not CurrentActionData.parkingId then return end

    local parking       = Config.Parkings[CurrentActionData.parkingId]
    local isBoatParking = parking.type == "boat"
    local spawnCoords   = isBoatParking
        and vector3(parking.spawnPoint.coords.x, parking.spawnPoint.coords.y, parking.spawnPoint.coords.z + 0.5)
        or  parking.spawnPoint.coords

    Bridge.SpawnVehicle(vehicleData.model, spawnCoords, parking.spawnPoint.heading, function(vehicle)
        if not DoesEntityExist(vehicle) then
            Bridge.Notify('Erreur lors de la récupération du véhicule', 'error')
            return
        end
        Bridge.SetVehicleProperties(vehicle, vehicleData)
        SetVehicleFixed(vehicle)
        SetVehicleDeformationFixed(vehicle)
        if isBoatParking then
            SetBoatAnchor(vehicle, false)
            SetVehicleOnGroundProperly(vehicle)
        end
        TaskWarpPedIntoVehicle(PlayerPedId(), vehicle, -1)
        SetVehicleEngineOn(vehicle, true, true, false)
        local vehicleType = isBoatParking and "Bateau" or "Véhicule"
        Bridge.Notify(vehicleType .. ' de service récupéré', 'success')
    end)
end)
