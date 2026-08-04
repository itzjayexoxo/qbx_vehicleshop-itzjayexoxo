local config = require 'config.client'
local sharedConfig = require 'config.shared'
local vehiclesMenu = require 'client.vehicles'
local VEHICLES = exports.qbx_core:GetVehiclesByName()
local VEHICLES_HASH = exports.qbx_core:GetVehiclesByHash()
local insideShop
local showroomPoints = {}

local tabletOpen = false
local tabletContext

local function getTabletBranding()
    local tablet = config.tablet or {}
    return {
        title = tablet.title or 'Pink Motors',
        subtitle = tablet.subtitle or 'Drive in style ♡',
    }
end

local function getPlayerBankBalance()
    local playerData = QBX.PlayerData or {}
    local money = playerData.money or {}
    return tonumber(money.bank) or 0
end

---@param vehicleEntity table
---@return table?
local function normaliseOwnedVehicle(vehicleEntity)
    if not vehicleEntity then return end

    local model = vehicleEntity.modelName or vehicleEntity.model
    if not model then return end

    local vehicleData = VEHICLES[model]
    local props = vehicleEntity.props or {}
    local plate = props.plate or vehicleEntity.plate or 'UNKNOWN'

    return {
        id = vehicleEntity.id,
        model = model,
        name = vehicleData and vehicleData.name or model,
        brand = vehicleData and vehicleData.brand or 'Vehicle',
        plate = tostring(plate):upper(),
    }
end

---@param vehicles table?
---@return table
local function normaliseOwnedVehicles(vehicles)
    local result = {}
    for i = 1, #(vehicles or {}) do
        local vehicle = normaliseOwnedVehicle(vehicles[i])
        if vehicle then result[#result + 1] = vehicle end
    end
    return result
end

---@param vehicles table?
---@return table
local function normaliseFinancedVehicles(vehicles)
    local result = {}
    for i = 1, #(vehicles or {}) do
        local raw = vehicles[i]
        local vehicle = normaliseOwnedVehicle(raw)
        if vehicle then
            vehicle.balance = tonumber(raw.balance) or 0
            vehicle.paymentAmount = tonumber(raw.paymentamount) or 0
            vehicle.paymentsLeft = tonumber(raw.paymentsleft) or 0
            vehicle.financeTime = tonumber(raw.financetime) or 0
            result[#result + 1] = vehicle
        end
    end
    return result
end

---@param shopName string
---@return table
local function buildVehicleCatalog(shopName)
    local catalog = {}
    local seen = {}
    local shop = sharedConfig.shops[shopName]
    if not shop then return catalog end

    for i = 1, vehiclesMenu.count do
        local menuVehicle = vehiclesMenu.vehicles[i]
        if menuVehicle.shopType == shopName then
            local model = menuVehicle.args.toVehicle
            local vehicle = VEHICLES[model]
            if vehicle and not seen[model] then
                seen[model] = true
                catalog[#catalog + 1] = {
                    model = model,
                    name = vehicle.name,
                    brand = vehicle.brand,
                    price = tonumber(vehicle.price) or 0,
                    category = vehicle.category,
                    categoryLabel = shop.categories[vehicle.category] or vehicle.category,
                }
            end
        end
    end

    table.sort(catalog, function(a, b)
        local aName = ('%s %s'):format(a.brand, a.name):upper()
        local bName = ('%s %s'):format(b.brand, b.name):upper()
        return aName < bName
    end)

    return catalog
end

---@param shopName string
---@return table
local function buildCategories(shopName)
    local categories = {}
    local shop = sharedConfig.shops[shopName]
    if not shop then return categories end

    for key, label in pairs(shop.categories) do
        categories[#categories + 1] = { key = key, label = label }
    end

    table.sort(categories, function(a, b)
        return a.label:upper() < b.label:upper()
    end)

    return categories
end

local function closeVehicleTablet()
    if not tabletOpen then return end
    tabletOpen = false
    tabletContext = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

---@param shopName string
---@param targetVehicle integer
---@param initialPage? 'browse'|'finance'
local function openVehicleTablet(shopName, targetVehicle, initialPage)
    local shop = sharedConfig.shops[shopName]
    if not shop then return end

    local owned = normaliseOwnedVehicles(lib.callback.await('qbx_vehicleshop:server:GetOwnedVehicles') or {})
    local financed = normaliseFinancedVehicles(lib.callback.await('qbx_vehicleshop:server:GetFinancedVehicles') or {})
    local catalog = buildVehicleCatalog(shopName)
    local showroomVehicles = shop.showroomVehicles or {}
    local currentModel = showroomVehicles[targetVehicle] and showroomVehicles[targetVehicle].vehicle
    local currentVehicle

    for i = 1, #catalog do
        if catalog[i].model == currentModel then
            currentVehicle = catalog[i]
            break
        end
    end

    tabletContext = {
        shopName = shopName,
        targetVehicle = targetVehicle,
        mode = initialPage or 'browse',
    }
    tabletOpen = true
    SetNuiFocus(true, true)

    SendNUIMessage({
        action = initialPage == 'finance' and 'openFinance' or 'openShop',
        payload = {
            branding = getTabletBranding(),
            bankBalance = getPlayerBankBalance(),
            categories = buildCategories(shopName),
            vehicles = catalog,
            currentVehicle = currentVehicle or catalog[1],
            ownedVehicles = owned,
            financedVehicles = financed,
            shop = {
                name = shopName,
                type = shop.type,
                minimumDown = sharedConfig.finance.minimumDown,
                maximumPayments = sharedConfig.finance.maximumPayments,
                enableTestDrive = sharedConfig.enableTestDrive,
                enableBuy = sharedConfig.enableFreeUseBuy,
                enableFinance = sharedConfig.finance.enable,
            }
        }
    })
end

--- Opens the pink tablet directly on the finance page.
local function showFinancedVehiclesMenu()
    local shopName = insideShop or (sharedConfig.shops.pdm and 'pdm')
    if not shopName then
        for name in pairs(sharedConfig.shops) do
            shopName = name
            break
        end
    end

    if not shopName then return end
    openVehicleTablet(shopName, 1, 'finance')
end

---@param closestVehicle integer
---@return string
local function getVehName(closestVehicle)
    local vehicle = sharedConfig.shops[insideShop].showroomVehicles[closestVehicle].vehicle

    return VEHICLES[vehicle].name
end

---@param closestVehicle integer
---@return string
local function getVehPrice(closestVehicle)
    local vehicle = sharedConfig.shops[insideShop].showroomVehicles[closestVehicle].vehicle

    return lib.math.groupdigits(VEHICLES[vehicle].price)
end

---@param closestVehicle integer
---@return string
local function getVehBrand(closestVehicle)
    local vehicle = sharedConfig.shops[insideShop].showroomVehicles[closestVehicle].vehicle

    return VEHICLES[vehicle].brand
end

---@param targetShowroomVehicle integer Showroom position index
---@param buyVehicle string model
local function openFinance(targetShowroomVehicle, buyVehicle)
    local title = ('%s %s - $%s'):format(VEHICLES[buyVehicle].brand:upper(), VEHICLES[buyVehicle].name:upper(), getVehPrice(targetShowroomVehicle))
    local dialog = lib.inputDialog(title, {
        {
            type = 'number',
            label = locale('menus.financesubmit_downpayment')..sharedConfig.finance.minimumDown..'%',
            min = VEHICLES[buyVehicle].price * sharedConfig.finance.minimumDown / 100,
            max = VEHICLES[buyVehicle].price
        },
        {
            type = 'number',
            label = locale('menus.financesubmit_totalpayment')..sharedConfig.finance.maximumPayments,
            min = 2,
            max = sharedConfig.finance.maximumPayments
        }
    })

    if not dialog then return end

    local downPayment = tonumber(dialog[1])
    local paymentAmount = tonumber(dialog[2])

    if not downPayment or not paymentAmount then return end

    TriggerServerEvent('qbx_vehicleshop:server:financeVehicle', downPayment, paymentAmount, buyVehicle)
end

--- Opens a menu with list of vehicles based on given category
---@param category string
---@param targetVehicle number
local function openVehCatsMenu(category, targetVehicle)
    local categoryMenu = {}

    for i = 1, vehiclesMenu.count do
        local vehicle = vehiclesMenu.vehicles[i]
        if vehicle.category == category and vehicle.shopType == insideShop then
            vehicle.args.closestShop = insideShop
            vehicle.args.targetVehicle = targetVehicle
            categoryMenu[#categoryMenu + 1] = vehicle
        end
    end

    lib.registerContext({
        id = 'openVehCats',
        title = sharedConfig.shops[insideShop].categories[category],
        menu = 'vehicleCategories',
        options = categoryMenu
    })

    lib.showContext('openVehCats')
end

--- Opens a menu with list of vehicle categories
---@param targetVehicle integer
local function openVehicleCategoryMenu(targetVehicle)
    local categoryMenu = {}
    local sortedCategories = {}
    local categories = sharedConfig.shops[insideShop].categories

    for k, v in pairs(categories) do
        sortedCategories[#sortedCategories + 1] = {
            category = k,
            label = v
        }
    end

    table.sort(sortedCategories, function(a, b)
        return a.label:upper() < b.label:upper()
    end)

    for i = 1, #sortedCategories do
        categoryMenu[#categoryMenu + 1] = {
            title = sortedCategories[i].label,
            arrow = true,
            onSelect = function()
                openVehCatsMenu(sortedCategories[i].category, targetVehicle)
            end
        }
    end

    lib.registerContext({
        id = 'vehicleCategories',
        title = locale('menus.categories_header'),
        menu = 'vehicleMenu',
        options = categoryMenu
    })

    lib.showContext('vehicleCategories')
end

---@param targetVehicle integer Showroom position index
local function openCustomFinance(targetVehicle)
    local vehicle = sharedConfig.shops[insideShop].showroomVehicles[targetVehicle].vehicle
    local title = ('%s %s - $%s'):format(getVehBrand(targetVehicle):upper(), vehicle:upper(), getVehPrice(targetVehicle))
    local dialog = lib.inputDialog(title, {
        {
            type = 'number',
            label = locale('menus.financesubmit_downpayment')..sharedConfig.finance.minimumDown..'%',
        },
        {
            type = 'number',
            label = locale('menus.financesubmit_totalpayment')..sharedConfig.finance.maximumPayments,
        },
        {
            type = 'number',
            label = locale('menus.submit_ID'),
        }
    })

    if not dialog then return end

    local downPayment = tonumber(dialog[1])
    local paymentAmount = tonumber(dialog[2])
    local playerId = tonumber(dialog[3])

    if not downPayment or not paymentAmount or not playerId then return end

    TriggerServerEvent('qbx_vehicleshop:server:sellfinanceVehicle', downPayment, paymentAmount, vehicle, playerId)
end

---prompt client for playerId of another player
---@param vehModel string
---@return number? playerId
local function getPlayerIdInput(vehModel)
    local dialog = lib.inputDialog(VEHICLES[vehModel].name, {
        {
            type = 'number',
            label = locale('menus.submit_ID'),
            placeholder = 1
        }
    })

    if not dialog then return end
    if not dialog[1] then return end

    return tonumber(dialog[1])
end

---@param vehModel string
local function startTestDrive(vehModel)
    local playerId = getPlayerIdInput(vehModel)

    TriggerServerEvent('qbx_vehicleshop:server:customTestDrive', vehModel, playerId)
end

lib.onCache('vehicle', function(value)
    if value or not LocalPlayer.state.isInTestDrive then return end
    LocalPlayer.state:set('isInTestDrive', nil, true)
end)

---@param vehModel string
local function sellVehicle(vehModel)
    local playerId = getPlayerIdInput(vehModel)

    TriggerServerEvent('qbx_vehicleshop:server:sellShowroomVehicle', vehModel, playerId)
end

--- Opens the vehicle shop tablet.
---@param targetVehicle number
local function openVehicleSellMenu(targetVehicle)
    if not insideShop then return end
    openVehicleTablet(insideShop, targetVehicle, 'browse')
end

---@param shopName string
---@param entity number vehicle
---@param targetVehicle number
local function createVehicleTarget(shopName, entity, targetVehicle)
    local shop = sharedConfig.shops[shopName]

    exports.ox_target:addLocalEntity(entity, {
        {
            name = 'showVehicleOptions',
            icon = 'fas fa-car',
            label = locale('general.vehinteraction'),
            distance = shop.zone.targetDistance,
            groups = shop.job,
            onSelect = function()
                openVehicleSellMenu(targetVehicle)
            end
        }
    })
end

---@param shopName string
---@param coords vector4
---@param targetVehicle number
local function createVehicleZone(shopName, coords, targetVehicle)
    local shop = sharedConfig.shops[shopName]

    local boxZone = lib.zones.box({
        coords = coords.xyz,
        size = shop.zone.size,
        rotation = coords.w,
        debug = config.debugPoly,
        onEnter = function()
            if not insideShop then return end

            local job = sharedConfig.shops[insideShop].job
            if job and QBX.PlayerData.job.name ~= job then return end

            lib.showTextUI(locale('menus.keypress_vehicleViewMenu'))
        end,
        inside = function()
            if not insideShop then return end

            local job = sharedConfig.shops[insideShop].job
            if not IsControlJustPressed(0, 38) or job and QBX.PlayerData.job.name ~= job then return end

            openVehicleSellMenu(targetVehicle)
        end,
        onExit = function()
            lib.hideTextUI()
        end
    })
    return boxZone
end

--- Creates a shop
---@param shopShape vector3[]
---@param name string
local function createShop(shopShape, name)
    lib.zones.poly({
        name = name,
        points = shopShape,
        thickness = 5,
        debug = config.debugPoly,
        onEnter = function(self)
            insideShop = self.name
        end,
        onExit = function()
            if tabletOpen then closeVehicleTablet() end
            insideShop = nil
        end,
    })
end

---@param model string
---@param coords vector4
---@return number vehicleEntity
local function createShowroomVehicle(model, coords)
    lib.requestModel(model, 10000)
    local veh = CreateVehicle(model, coords.x, coords.y, coords.z, coords.w, false, true)
    SetModelAsNoLongerNeeded(model)
    SetVehicleOnGroundProperly(veh)
    SetEntityInvincible(veh, true)
    SetVehicleDirtLevel(veh, 0.0)
    SetVehicleDoorsLocked(veh, 10)
    FreezeEntityPosition(veh, true)
    SetVehicleNumberPlateText(veh, 'BUY ME')

    return veh
end

local function createShowroomVehiclePoint(data)
    local vehPoint = lib.points.new({
        coords = data.coords,
        heading = data.coords.w,
        distance = 300,
        shopName = data.shopName,
        vehiclePos = data.vehiclePos,
        model = data.model,
        veh = nil,
        boxZone = nil,
        onEnter = function(self)
            self.veh = createShowroomVehicle(self.model, vec4(self.coords.x, self.coords.y, self.coords.z, self.heading))

            if config.useTarget then
                createVehicleTarget(self.shopName, self.veh, self.vehiclePos)
            else
                self.boxZone = createVehicleZone(self.shopName, self.coords, self.vehiclePos)
            end
        end,
        onExit = function(self)
            if config.useTarget then
                exports.ox_target:removeLocalEntity(self.veh, 'showVehicleOptions')
            else
                self.boxZone:remove()
            end

            if DoesEntityExist(self.veh) then
                DeleteEntity(self.veh)
            end

            self.veh = nil
            self.boxZone = nil
        end
    })

    return vehPoint
end

--- Starts the pink NUI test-drive timer.
---@param time integer seconds
local function startTestDriveTimer(time)
    local startedAt = GetGameTimer()
    local lastSecond = -1

    CreateThread(function()
        local playerState = LocalPlayer.state
        while playerState.isInTestDrive do
            local elapsed = math.floor((GetGameTimer() - startedAt) / 1000)
            local secondsLeft = math.max(0, math.ceil(time - elapsed))

            if secondsLeft ~= lastSecond then
                lastSecond = secondsLeft
                SendNUIMessage({ action = 'testDriveTimer', seconds = secondsLeft })
            end

            Wait(200)
        end

        SendNUIMessage({ action = 'testDriveTimer', seconds = 0 })
        exports.qbx_core:Notify(locale('general.testdrive_complete'), 'success')
    end)
end

AddStateBagChangeHandler('isInTestDrive', ('player:%s'):format(cache.serverId), function(_, _, value)
    if not value then return end

    while not cache.vehicle do
        Wait(10)
    end

    exports.qbx_core:Notify(locale('general.testdrive_timenoti', value), 'inform')
    startTestDriveTimer(value * 60)
end)

--- Swaps the chosen vehicle with another one
---@param data {toVehicle: string, targetVehicle: integer, closestShop: string}
RegisterNetEvent('qbx_vehicleshop:client:swapVehicle', function(data)
    local shopName = data.closestShop
    local dataTargetVehicle = sharedConfig.shops[shopName].showroomVehicles[data.targetVehicle]
    local vehPoint = showroomPoints[shopName][data.targetVehicle]

    if not vehPoint or dataTargetVehicle.vehicle == data.toVehicle then return end

    if not IsModelInCdimage(data.toVehicle) then
        lib.print.error(('Failed to find model for "%s". Vehicle might not be streamed?'):format(data.toVehicle))
        return
    end

    dataTargetVehicle.vehicle = data.toVehicle
    vehPoint.model = data.toVehicle
    if vehPoint.currentDistance <= vehPoint.distance then
        vehPoint:onExit()
        vehPoint:onEnter()
    end
end)

local function confirmTrade(confirmationText)
    local accepted

    exports.npwd:createSystemNotification({
        uniqId = "vehicleShop:confirmTrade",
        content = confirmationText,
        secondary = "Confirm Trade",
        keepOpen = true,
        duration = 10000,
        controls = true,
        onConfirm = function()
            accepted = true
        end,
        onCancel = function()
            accepted = false
        end,
    })

    while not accepted do
        Wait(100)
    end

    return accepted
end

lib.callback.register('qbx_vehicleshop:client:confirmFinance', function(financeData)
    local alert = lib.alertDialog({
        header = locale('general.financed_vehicle_header'),
        content = locale('general.financed_vehicle_warning', lib.math.groupdigits(financeData.balance), lib.math.groupdigits(financeData.paymentamount), financeData.timer),
        centered = true,
        cancel = true,
        labels = {
            cancel = 'No',
            confirm = 'Yes',
        }
    })
    return alert
end)

lib.callback.register('qbx_vehicleshop:client:confirmTrade', function(vehicle, sellAmount)
    local confirmationText = locale('general.transfervehicle_confirm', VEHICLES_HASH[vehicle].brand, VEHICLES_HASH[vehicle].name, lib.math.groupdigits(sellAmount) or 0)

    if GetResourceState('npwd') ~= 'started' then
        local input = lib.inputDialog(confirmationText, {
            {
                type = 'checkbox',
                label = 'Confirm'
            },
        })
        return input?[1]
    end

    return confirmTrade(confirmationText)
end)

--- Thread to create blips
CreateThread(function()
    if sharedConfig.finance.enable then
        if config.useTarget then
            exports.ox_target:addBoxZone({
                coords = sharedConfig.finance.zone,
                size = vec3(2, 2, 4),
                rotation = 0,
                debug = config.debugPoly,
                options = {
                    {
                        name = 'showFinanceMenu',
                        icon = 'fas fa-money-check',
                        label = locale('menus.finance_menu'),
                        onSelect = function()
                            showFinancedVehiclesMenu()
                        end
                    }
                }
            })
        else
            lib.zones.box({
                coords = sharedConfig.finance.zone,
                size = vec3(2, 2, 4),
                rotation = 0,
                debug = config.debugPoly,
                onEnter = function()
                    lib.showTextUI(locale('menus.keypress_showFinanceMenu'))
                end,
                inside = function()
                    if IsControlJustPressed(0, 38) then
                        showFinancedVehiclesMenu()
                    end
                end,
                onExit = function()
                    lib.hideTextUI()
                end
            })
        end
    end

    for _, v in pairs(sharedConfig.shops) do
        local blip = v.blip
        if blip.show then
            local dealer = AddBlipForCoord(blip.coords.x, blip.coords.y, blip.coords.z)
            SetBlipSprite(dealer, blip.sprite)
            SetBlipDisplay(dealer, 4)
            SetBlipScale(dealer, 0.70)
            SetBlipAsShortRange(dealer, true)
            SetBlipColour(dealer, blip.color)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(blip.label)
            EndTextCommandSetBlipName(dealer)
        end
    end

    for shopName, shop in pairs(sharedConfig.shops) do
        createShop(shop.zone.shape, shopName)
        showroomPoints[shopName] = {}

        local showroomVehicles = sharedConfig.shops[shopName].showroomVehicles
        for i = 1, #showroomVehicles do
            local showroomVehicle = showroomVehicles[i]
            showroomPoints[shopName][i] = createShowroomVehiclePoint({
                coords = showroomVehicle.coords,
                shopName = shopName,
                vehiclePos = i,
                model = showroomVehicle.vehicle
            })
        end
    end
end)

--- Handles test drive requests from cardealer employees
---@param data {vehicle: string}
RegisterNetEvent('qbx_vehicleshop:client:testDrive', function(data)
    if not data or not data.vehicle then return end
    TriggerServerEvent('qbx_vehicleshop:server:testDrive', data.vehicle)
end)

RegisterNUICallback('close', function(_, cb)
    closeVehicleTablet()
    cb({ ok = true })
end)

RegisterNUICallback('selectVehicle', function(data, cb)
    if not tabletContext or not data or not data.model then
        cb({ ok = false })
        return
    end

    TriggerServerEvent('qbx_vehicleshop:server:swapVehicle', {
        toVehicle = data.model,
        targetVehicle = tabletContext.targetVehicle,
        closestShop = tabletContext.shopName,
    })

    cb({ ok = true })
end)

RegisterNUICallback('shopAction', function(data, cb)
    if not tabletContext or not data or not data.action or not data.model then
        cb({ ok = false })
        return
    end

    local shop = sharedConfig.shops[tabletContext.shopName]
    if not shop then
        cb({ ok = false })
        return
    end

    local action = data.action
    local model = data.model

    if action == 'testDrive' then
        if shop.type == 'free-use' then
            TriggerServerEvent('qbx_vehicleshop:server:testDrive', model)
        else
            TriggerServerEvent('qbx_vehicleshop:server:customTestDrive', model, tonumber(data.playerId))
        end
    elseif action == 'buy' and shop.type == 'free-use' then
        TriggerServerEvent('qbx_vehicleshop:server:buyShowroomVehicle', model)
    elseif action == 'sell' and shop.type ~= 'free-use' then
        TriggerServerEvent('qbx_vehicleshop:server:sellShowroomVehicle', model, tonumber(data.playerId))
    elseif action == 'finance' then
        local downPayment = tonumber(data.downPayment)
        local payments = tonumber(data.payments)
        if shop.type == 'free-use' then
            TriggerServerEvent('qbx_vehicleshop:server:financeVehicle', downPayment, payments, model)
        else
            TriggerServerEvent('qbx_vehicleshop:server:sellfinanceVehicle', downPayment, payments, model, tonumber(data.playerId))
        end
    else
        cb({ ok = false })
        return
    end

    closeVehicleTablet()
    cb({ ok = true })
end)

local function getRefreshedTabletVehicles()
    Wait(700)
    return {
        bankBalance = getPlayerBankBalance(),
        ownedVehicles = normaliseOwnedVehicles(lib.callback.await('qbx_vehicleshop:server:GetOwnedVehicles') or {}),
        financedVehicles = normaliseFinancedVehicles(lib.callback.await('qbx_vehicleshop:server:GetFinancedVehicles') or {}),
    }
end

RegisterNUICallback('financePayment', function(data, cb)
    local amount = tonumber(data and data.amount)
    local vehId = tonumber(data and data.vehId)
    if not amount or not vehId then
        cb({ ok = false })
        return
    end

    TriggerServerEvent('qbx_vehicleshop:server:financePayment', amount, vehId)
    local payload = getRefreshedTabletVehicles()
    payload.ok = true
    cb(payload)
end)

RegisterNUICallback('financePayoff', function(data, cb)
    local vehId = tonumber(data and data.vehId)
    if not vehId then
        cb({ ok = false })
        return
    end

    TriggerServerEvent('qbx_vehicleshop:server:financePaymentFull', vehId)
    local payload = getRefreshedTabletVehicles()
    payload.ok = true
    cb(payload)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    SetNuiFocus(false, false)
end)

