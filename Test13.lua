-- San Diego Auto Farm - ПОЛНОСТЬЮ АВТОМАТИЧЕСКАЯ ВЕРСИЯ
-- Сам находит точки, сам летает, сам покупает и продаёт
-- Никаких команд в чат не нужно!

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

local farming = false
local farmThread = nil

-- ===== НАСТРОЙКИ =====
local flySpeed = 100
local heightOffset = 5
local buyAmount = 5

-- Имена RemoteEvent'ов (попробует все варианты)
local buyRemotes = {"BuyRing", "BuyRings", "buyRing", "buyRings", "PurchaseRing", "PurchaseItem"}
local sellRemotes = {"SellRing", "SellRings", "sellRing", "sellRings", "SellItem", "SellItems"}
local launderRemotes = {"LaunderMoney", "Launder", "launderMoney", "MoneyLaunder", "WashMoney"}

-- Имена объектов для поиска (попробует все варианты)
local shopNames = {"Ring Shop", "RingStore", "Jewelry Store", "Black Market", "Черный рынок", "Shop", "Магазин"}
local buyerNames = {"Скупщик контрабанды", "Скупщик", "Ring Buyer", "Buyer", "NPC Buyer", "Seller"}
local laundryNames = {"Money Laundry", "Laundry", "Launder", "Отмыв денег", "Money Wash", "Wash"}
-- =====================

-- Кэш позиций
local cachedShop = nil
local cachedBuyer = nil
local cachedLaundry = nil

-- Получение HRP
local function getHRP()
    local char = LocalPlayer.Character
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart")
end

-- Поиск позиции объекта по именам
local function findPosition(names)
    for _, obj in ipairs(Workspace:GetDescendants()) do
        for _, name in ipairs(names) do
            if string.lower(obj.Name) == string.lower(name) then
                if obj:IsA("BasePart") then
                    return obj.Position
                elseif obj:IsA("Model") then
                    local primary = obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChild("Torso") or obj:FindFirstChild("Head") or obj.PrimaryPart
                    if primary then
                        return primary.Position
                    end
                end
            end
        end
    end
    return nil
end

-- Поиск позиций один раз и кэширование
local function findPositions()
    if cachedShop and cachedBuyer then
        return cachedShop, cachedBuyer, cachedLaundry
    end
    
    cachedShop = findPosition(shopNames)
    cachedBuyer = findPosition(buyerNames)
    cachedLaundry = findPosition(laundryNames)
    
    if not cachedShop then
        warn("[AutoFarm] Магазин не найден! Ищу по-другому...")
        -- Пробуем найти ProximityPrompt с похожим текстом
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("ProximityPrompt") then
                local text = obj.ActionText or ""
                if text:find("Ring") or text:find("Кольц") then
                    cachedShop = obj.Parent.Position
                    break
                end
            end
        end
    end
    
    if not cachedBuyer then
        warn("[AutoFarm] Скупщик не найден! Ищу по-другому...")
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("ProximityPrompt") then
                local text = obj.ActionText or ""
                if text:find("Sell") or text:find("Продать") or text:find("Скуп") then
                    cachedBuyer = obj.Parent.Position
                    break
                end
            end
        end
    end
    
    if not cachedLaundry then
        warn("[AutoFarm] Отмыв не найден! Ищу по-другому...")
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("ProximityPrompt") then
                local text = obj.ActionText or ""
                if text:find("Launder") or text:find("Отмыть") or text:find("Wash") then
                    cachedLaundry = obj.Parent.Position
                    break
                end
            end
        end
    end
    
    return cachedShop, cachedBuyer, cachedLaundry
end

-- Определение высоты земли
local function getGroundY(x, z)
    local rayOrigin = Vector3.new(x, 500, z)
    local rayDirection = Vector3.new(0, -1000, 0)
    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Blacklist
    raycastParams.FilterDescendantsInstances = {LocalPlayer.Character}
    local result = Workspace:Raycast(rayOrigin, rayDirection, raycastParams)
    if result then
        return result.Position.Y
    else
        return 100
    end
end

-- Полёт к точке
local function flyTo(targetPos)
    local hrp = getHRP()
    if not hrp then return false end
    
    local targetY = getGroundY(targetPos.X, targetPos.Z) + heightOffset
    local target = Vector3.new(targetPos.X, targetY, targetPos.Z)
    local startPos = hrp.Position
    local distance = (target - startPos).Magnitude
    
    if distance < 1 then
        hrp.CFrame = CFrame.new(target)
        return true
    end
    
    local totalTime = distance / flySpeed
    local elapsed = 0
    local lastGroundCheck = 0
    
    while elapsed < totalTime and farming do
        local dt = RunService.Heartbeat:Wait()
        elapsed += dt
        local alpha = math.min(elapsed / totalTime, 1)
        local newPos = startPos:Lerp(target, alpha)
        
        lastGroundCheck += dt
        if lastGroundCheck >= 0.2 then
            local groundY = getGroundY(newPos.X, newPos.Z)
            newPos = Vector3.new(newPos.X, groundY + heightOffset, newPos.Z)
            lastGroundCheck = 0
        end
        
        hrp.CFrame = CFrame.new(newPos)
    end
    return true
end

-- Поиск RemoteEvent по списку имён
local function findRemote(names)
    for _, name in ipairs(names) do
        local remote = ReplicatedStorage:FindFirstChild(name)
        if remote then return remote end
        remote = ReplicatedStorage:FindFirstChild(name, true)
        if remote then return remote end
        remote = Workspace:FindFirstChild(name)
        if remote then return remote end
    end
    return nil
end

-- Отправка RemoteEvent
local function fireRemote(names, args)
    local remote = findRemote(names)
    if remote then
        if args then
            remote:FireServer(args)
        else
            remote:FireServer()
        end
        return true
    end
    return false
end

-- Активация ProximityPrompt рядом с позицией
local function activatePromptNear(position)
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("ProximityPrompt") then
            local objPos = obj.Parent and obj.Parent.Position
            if objPos and (objPos - position).Magnitude < 10 then
                obj:InputHoldBegin()
                task.wait(0.3)
                obj:InputHoldEnd()
                return true
            end
        end
    end
    return false
end

-- Основной цикл
local function farmLoop()
    while farming do
        local hrp = getHRP()
        if not hrp then
            task.wait(0.5)
            continue
        end
        
        local success, err = pcall(function()
            -- Ищем позиции (кэшируются)
            local shopPos, buyerPos, laundryPos = findPositions()
            
            if not shopPos or not buyerPos then
                warn("[AutoFarm] Точки не найдены! Продолжаю поиск...")
                task.wait(2)
                cachedShop = nil
                cachedBuyer = nil
                cachedLaundry = nil
                return
            end
            
            print("[AutoFarm] Магазин:", shopPos)
            print("[AutoFarm] Скупщик:", buyerPos)
            if laundryPos then print("[AutoFarm] Отмыв:", laundryPos) end
            
            -- 1. Покупка
            print("[AutoFarm] Летим в магазин...")
            flyTo(shopPos)
            task.wait(0.5)
            
            print("[AutoFarm] Покупаем 5 колец...")
            local buySuccess = fireRemote(buyRemotes, buyAmount)
            if not buySuccess then
                buySuccess = activatePromptNear(shopPos)
            end
            task.wait(0.5)
            
            -- 2. Продажа
            print("[AutoFarm] Летим к скупщику...")
            flyTo(buyerPos)
            task.wait(0.5)
            
            print("[AutoFarm] Продаём кольца...")
            local sellSuccess = fireRemote(sellRemotes, nil)
            if not sellSuccess then
                sellSuccess = activatePromptNear(buyerPos)
            end
            task.wait(0.5)
            
            -- 3. Отмыв
            if laundryPos then
                print("[AutoFarm] Летим на отмыв...")
                flyTo(laundryPos)
                task.wait(0.5)
                
                print("[AutoFarm] Отмываем деньги...")
                local launderSuccess = fireRemote(launderRemotes, nil)
                if not launderSuccess then
                    activatePromptNear(laundryPos)
                end
                task.wait(0.5)
            end
        end)
        
        if not success then
            warn("[AutoFarm] Ошибка:", err)
            task.wait(2)
        end
        
        task.wait(0.5)
    end
end

-- UI
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SanDiegoFarmUI"
screenGui.ResetOnSpawn = false
screenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, 200, 0, 70)
mainFrame.Position = UDim2.new(0, 20, 0, 20)
mainFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

local titleBar = Instance.new("TextButton")
titleBar.Size = UDim2.new(1, 0, 0, 22)
titleBar.BackgroundColor3 = Color3.fromRGB(45, 45, 50)
titleBar.BorderSizePixel = 0
titleBar.Text = "San Diego AutoFarm"
titleBar.TextColor3 = Color3.fromRGB(255, 255, 255)
titleBar.Font = Enum.Font.GothamBold
titleBar.TextSize = 12
titleBar.Parent = mainFrame

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(1, -20, 0, 36)
toggleBtn.Position = UDim2.new(0, 10, 0, 28)
toggleBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
toggleBtn.BorderSizePixel = 0
toggleBtn.Text = "АВТО-ФАРМ: ВЫКЛ"
toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 14
toggleBtn.Parent = mainFrame

local collapsed = false
titleBar.Activated:Connect(function()
    collapsed = not collapsed
    mainFrame.Size = collapsed and UDim2.new(0, 200, 0, 22) or UDim2.new(0, 200, 0, 70)
    toggleBtn.Visible = not collapsed
end)

toggleBtn.Activated:Connect(function()
    farming = not farming
    if farming then
        toggleBtn.Text = "АВТО-ФАРМ: ВКЛ"
        toggleBtn.BackgroundColor3 = Color3.fromRGB(50, 200, 50)
        cachedShop = nil
        cachedBuyer = nil
        cachedLaundry = nil
        farmThread = task.spawn(farmLoop)
    else
        toggleBtn.Text = "АВТО-ФАРМ: ВЫКЛ"
        toggleBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
        if farmThread then
            task.cancel(farmThread)
            farmThread = nil
        end
    end
end)

print("[AutoFarm] Скрипт загружен!")
print("[AutoFarm] Просто нажмите кнопку ВКЛ/ВЫКЛ")
print("[AutoFarm] Скрипт сам найдёт магазин, скупщика и отмыв!")
