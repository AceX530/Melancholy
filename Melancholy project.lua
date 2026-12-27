    --!nocheck
    --!nolint
    --[[
        Melancholy — Linoria admin menu for Street Life Remastered.

        LinoriaLib is inlined below, so there is no ModuleScript, no `require` and no
        HTTP request. Two ways to run it:

        * LocalScript under StarterPlayerScripts in your place, then press Play
        * pasted into a client-side console and executed

        Tabs: Combat (weapon flags), Visuals (FOV, FPS/ping), UI Settings.
        RightShift toggles the window. The Close button in UI Settings unloads cleanly.
    ]]

    local Library = (function()
    --[[
        LinoriaLibrary.lua -- LinoriaLib by violin-suzutsuki (MIT licence)
        https://github.com/violin-suzutsuki/LinoriaLib

        Patched for Roblox Studio so it loads as a ModuleScript inside a place:
        1. executor global env access -> Library.Toggles / Library.Options
        2. ScreenGui in CoreGui       -> LocalPlayer.PlayerGui (CoreGui is protected)
        3. protectgui / syn.protect_gui -> no-op
        4. Drawing (custom cursor)    -> no-op stub; the cursor simply does not draw
        5. loaded with require()      -> no loadstring / game:HttpGet needed

        Not included: ThemeManager and SaveManager, which need executor file
        functions (writefile / isfolder / makefolder).
    ]]

    local InputService = game:GetService('UserInputService');
    local TextService = game:GetService('TextService');
    local CoreGui = game:GetService('CoreGui');
    local Teams = game:GetService('Teams');
    local Players = game:GetService('Players');
    local RunService = game:GetService('RunService')
    local TweenService = game:GetService('TweenService');
    local RenderStepped = RunService.RenderStepped;
    local LocalPlayer = Players.LocalPlayer;
    if not LocalPlayer then
        local t0 = tick()
        repeat task.wait(0.05); LocalPlayer = Players.LocalPlayer
        until LocalPlayer or (tick() - t0 >= 3)
    end
    local Mouse = LocalPlayer and LocalPlayer:GetMouse();

    -- Executor GUI protection & safe parenting helper
    local function ProtectGui(gui)
        if not gui then return end
        pcall(function()
            if typeof(protectgui) == "function" then
                protectgui(gui)
            elseif typeof(protect_gui) == "function" then
                protect_gui(gui)
            elseif syn and typeof(syn.protect_gui) == "function" then
                syn.protect_gui(gui)
            end
        end)
    end

    local function getSafeUIParent()
        -- 1. Prefer executor's hidden UI container (safe from Byfron & anti-cheat detections)
        if typeof(gethui) == "function" then
            local ok, r = pcall(gethui)
            if ok and r then return r end
        end
        if typeof(get_hidden_gui) == "function" then
            local ok, r = pcall(get_hidden_gui)
            if ok and r then return r end
        end

        -- 2. Fallback to PlayerGui (never parent directly to CoreGui to avoid Byfron Error 268)
        return LocalPlayer and (LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 5))
    end

    -- Studio build: `Drawing` is executor-only. The library only uses it to draw the
    -- custom mouse cursor, so a stub keeps everything else working.
    local function noopDrawing()
        return setmetatable({}, {
            __index = function() return function() end end;
            __newindex = function() end;
        });
    end
    local Drawing = Drawing or { new = function() return noopDrawing() end };

    local ScreenGui = Instance.new('ScreenGui');
    ScreenGui.Name = "RobloxPlayerGui_" .. tostring(math.random(100000, 999999));
    ScreenGui.ResetOnSpawn = false;
    ProtectGui(ScreenGui);
    ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global;
    ScreenGui.Parent = getSafeUIParent();

    local Toggles = {};
    local Options = {};

    -- Studio build: the executor global env is gone; Toggles and Options are
    -- attached to the returned Library table at the end of this file.

    local Library = {
        Registry = {};
        RegistryMap = {};

        HudRegistry = {};

        FontColor = Color3.fromRGB(255, 255, 255);
        MainColor = Color3.fromRGB(28, 28, 28);
        BackgroundColor = Color3.fromRGB(20, 20, 20);
        AccentColor = Color3.fromRGB(0, 85, 255);
        OutlineColor = Color3.fromRGB(50, 50, 50);
        RiskColor = Color3.fromRGB(255, 50, 50),

        Black = Color3.new(0, 0, 0);
        Font = Enum.Font.Code,

        OpenedFrames = {};
        DependencyBoxes = {};

        Signals = {};
        ScreenGui = ScreenGui;
    };

    local RainbowStep = 0
    local Hue = 0

    table.insert(Library.Signals, RenderStepped:Connect(function(Delta)
        RainbowStep = RainbowStep + Delta

        if RainbowStep >= (1 / 60) then
            RainbowStep = 0

            Hue = Hue + (1 / 400);

            if Hue > 1 then
                Hue = 0;
            end;

            Library.CurrentRainbowHue = Hue;
            Library.CurrentRainbowColor = Color3.fromHSV(Hue, 0.8, 1);
        end
    end))

    local function GetPlayersString()
        local PlayerList = Players:GetPlayers();

        for i = 1, #PlayerList do
            PlayerList[i] = PlayerList[i].Name;
        end;

        table.sort(PlayerList, function(str1, str2) return str1 < str2 end);

        return PlayerList;
    end;

    local function GetTeamsString()
        local TeamList = Teams:GetTeams();

        for i = 1, #TeamList do
            TeamList[i] = TeamList[i].Name;
        end;

        table.sort(TeamList, function(str1, str2) return str1 < str2 end);
        
        return TeamList;
    end;

    function Library:SafeCallback(f, ...)
        if (not f) then
            return;
        end;

        if not Library.NotifyOnError then
            return f(...);
        end;

        local success, event = pcall(f, ...);

        if not success then
            local _, i = event:find(":%d+: ");

            if not i then
                return Library:Notify(event);
            end;

            return Library:Notify(event:sub(i + 1), 3);
        end;
    end;

    function Library:AttemptSave()
        if Library.SaveManager then
            Library.SaveManager:Save();
        end;
    end;

    function Library:Create(Class, Properties)
        local _Instance = Class;

        if type(Class) == 'string' then
            _Instance = Instance.new(Class);
        end;

        for Property, Value in next, Properties do
            _Instance[Property] = Value;
        end;

        return _Instance;
    end;

    function Library:ApplyTextStroke(Inst)
        Inst.TextStrokeTransparency = 1;

        Library:Create('UIStroke', {
            Color = Color3.new(0, 0, 0);
            Thickness = 1;
            LineJoinMode = Enum.LineJoinMode.Miter;
            Parent = Inst;
        });
    end;

    function Library:CreateLabel(Properties, IsHud)
        local _Instance = Library:Create('TextLabel', {
            BackgroundTransparency = 1;
            Font = Library.Font;
            TextColor3 = Library.FontColor;
            TextSize = 16;
            TextStrokeTransparency = 0;
        });

        Library:ApplyTextStroke(_Instance);

        Library:AddToRegistry(_Instance, {
            TextColor3 = 'FontColor';
        }, IsHud);

        return Library:Create(_Instance, Properties);
    end;

    function Library:MakeDraggable(Instance, Cutoff)
        Instance.Active = true;

        local dragging = false;
        local startMouse = nil;
        local startPos = nil;

        Library:GiveSignal(InputService.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 and Instance.Visible and Instance.Parent then
                if Library.SliderDragging or InputService:GetFocusedTextBox() or Library:MouseIsOverOpenedFrame() then return end;

                local mousePos = InputService:GetMouseLocation();
                local absPos = Instance.AbsolutePosition;
                local absSize = Instance.AbsoluteSize;

                local inX = mousePos.X >= absPos.X and mousePos.X <= (absPos.X + absSize.X);
                local inY = mousePos.Y >= absPos.Y and mousePos.Y <= (absPos.Y + (Cutoff or 40));
                if not (inX and inY) then
                    return;
                end;

                dragging = true;
                startMouse = mousePos;
                startPos = Instance.Position;
            end;
        end));

        Library:GiveSignal(InputService.InputEnded:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                dragging = false;
            end;
        end));

        Library:GiveSignal(RenderStepped:Connect(function()
            if not dragging or Library.SliderDragging or not Instance.Parent or not Instance.Visible then
                dragging = false;
                return;
            end;
            local delta = InputService:GetMouseLocation() - startMouse;
            Instance.Position = UDim2.new(
                startPos.X.Scale,
                startPos.X.Offset + delta.X,
                startPos.Y.Scale,
                startPos.Y.Offset + delta.Y
            );
        end));
    end;

    function Library:AddToolTip(InfoStr, HoverInstance)
        return;
    end;

    local function _UnusedAddToolTip(InfoStr, HoverInstance)
        local X, Y = Library:GetTextBounds(InfoStr, Library.Font, 14);
        local Tooltip = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor,
            BorderColor3 = Library.OutlineColor,

            Size = UDim2.fromOffset(X + 5, Y + 4),
            ZIndex = 100,
            Parent = Library.ScreenGui,

            Visible = false,
        })

        local Label = Library:CreateLabel({
            Position = UDim2.fromOffset(3, 1),
            Size = UDim2.fromOffset(X, Y);
            TextSize = 14;
            Text = InfoStr,
            TextColor3 = Library.FontColor,
            TextXAlignment = Enum.TextXAlignment.Left;
            ZIndex = Tooltip.ZIndex + 1,

            Parent = Tooltip;
        });

        Library:AddToRegistry(Tooltip, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        });

        Library:AddToRegistry(Label, {
            TextColor3 = 'FontColor',
        });

        local IsHovering = false

        HoverInstance.MouseEnter:Connect(function()
            if Library:MouseIsOverOpenedFrame() then
                return
            end

            IsHovering = true

            Tooltip.Position = UDim2.fromOffset(Mouse.X + 15, Mouse.Y + 12)
            Tooltip.Visible = true

            while IsHovering do
                RunService.Heartbeat:Wait()
                Tooltip.Position = UDim2.fromOffset(Mouse.X + 15, Mouse.Y + 12)
            end
        end)

        HoverInstance.MouseLeave:Connect(function()
            IsHovering = false
            Tooltip.Visible = false
        end)
    end

    function Library:OnHighlight(HighlightInstance, Instance, Properties, PropertiesDefault)
        HighlightInstance.MouseEnter:Connect(function()
            local Reg = Library.RegistryMap[Instance];

            for Property, ColorIdx in next, Properties do
                Instance[Property] = Library[ColorIdx] or ColorIdx;

                if Reg and Reg.Properties[Property] then
                    Reg.Properties[Property] = ColorIdx;
                end;
            end;
        end)

        HighlightInstance.MouseLeave:Connect(function()
            local Reg = Library.RegistryMap[Instance];

            for Property, ColorIdx in next, PropertiesDefault do
                Instance[Property] = Library[ColorIdx] or ColorIdx;

                if Reg and Reg.Properties[Property] then
                    Reg.Properties[Property] = ColorIdx;
                end;
            end;
        end)
    end;

    function Library:MouseIsOverOpenedFrame()
        local ml = InputService:GetMouseLocation();
        local mx = ScreenGui.IgnoreGuiInset and ml.X or Mouse.X;
        local my = ScreenGui.IgnoreGuiInset and ml.Y or Mouse.Y;
        for Frame, _ in next, Library.OpenedFrames do
            local AbsPos, AbsSize = Frame.AbsolutePosition, Frame.AbsoluteSize;

            if mx >= AbsPos.X and mx <= AbsPos.X + AbsSize.X
                and my >= AbsPos.Y and my <= AbsPos.Y + AbsSize.Y then

                return true;
            end;
        end;
    end;

    function Library:IsMouseOverFrame(Frame)
        local ml = InputService:GetMouseLocation();
        local mx = ScreenGui.IgnoreGuiInset and ml.X or Mouse.X;
        local my = ScreenGui.IgnoreGuiInset and ml.Y or Mouse.Y;
        local AbsPos, AbsSize = Frame.AbsolutePosition, Frame.AbsoluteSize;

        if mx >= AbsPos.X and mx <= AbsPos.X + AbsSize.X
            and my >= AbsPos.Y and my <= AbsPos.Y + AbsSize.Y then

            return true;
        end;
    end;

    function Library:UpdateDependencyBoxes()
        for _, Depbox in next, Library.DependencyBoxes do
            Depbox:Update();
        end;
    end;

    function Library:MapValue(Value, MinA, MaxA, MinB, MaxB)
        return (1 - ((Value - MinA) / (MaxA - MinA))) * MinB + ((Value - MinA) / (MaxA - MinA)) * MaxB;
    end;

    function Library:GetTextBounds(Text, Font, Size, Resolution)
        local Bounds = TextService:GetTextSize(Text, Size, Font, Resolution or Vector2.new(1920, 1080))
        return Bounds.X, Bounds.Y
    end;

    function Library:GetDarkerColor(Color)
        local H, S, V = Color3.toHSV(Color);
        return Color3.fromHSV(H, S, V / 1.5);
    end;
    Library.AccentColorDark = Library:GetDarkerColor(Library.AccentColor);

    function Library:AddToRegistry(Instance, Properties, IsHud)
        local Idx = #Library.Registry + 1;
        local Data = {
            Instance = Instance;
            Properties = Properties;
            Idx = Idx;
        };

        table.insert(Library.Registry, Data);
        Library.RegistryMap[Instance] = Data;

        if IsHud then
            table.insert(Library.HudRegistry, Data);
        end;
    end;

    function Library:RemoveFromRegistry(Instance)
        local Data = Library.RegistryMap[Instance];

        if Data then
            for Idx = #Library.Registry, 1, -1 do
                if Library.Registry[Idx] == Data then
                    table.remove(Library.Registry, Idx);
                end;
            end;

            for Idx = #Library.HudRegistry, 1, -1 do
                if Library.HudRegistry[Idx] == Data then
                    table.remove(Library.HudRegistry, Idx);
                end;
            end;

            Library.RegistryMap[Instance] = nil;
        end;
    end;

    function Library:UpdateColorsUsingRegistry()
        Library.AccentColorDark = Library:GetDarkerColor(Library.AccentColor)

        for Idx, Object in next, Library.Registry do
            local inst = Object.Instance
            if inst and inst.Parent then
                for Property, ColorIdx in next, Object.Properties do
                    if type(ColorIdx) == 'string' then
                        local col = Library[ColorIdx]
                        if col then
                            inst[Property] = col
                        end
                    elseif type(ColorIdx) == 'function' then
                        pcall(function() inst[Property] = ColorIdx() end)
                    end
                end
            end
        end
    end;

    function Library:GiveSignal(Signal)
        -- Only used for signals not attached to library instances, as those should be cleaned up on object destruction by Roblox
        table.insert(Library.Signals, Signal)
    end

    function Library:Unload()
        -- Unload all of the signals
        for Idx = #Library.Signals, 1, -1 do
            local Connection = table.remove(Library.Signals, Idx)
            Connection:Disconnect()
        end

        -- Call our unload callback, maybe to undo some hooks etc
        if Library.OnUnload then
            Library.OnUnload()
        end

        ScreenGui:Destroy()
    end

    function Library:OnUnload(Callback)
        Library.OnUnload = Callback
    end

    Library:GiveSignal(ScreenGui.DescendantRemoving:Connect(function(Instance)
        if Library.RegistryMap[Instance] then
            Library:RemoveFromRegistry(Instance);
        end;
    end))

    local BaseAddons = {};

    do
        local Funcs = {};

        function Funcs:AddColorPicker(Idx, Info)
            local ToggleLabel = self.TextLabel;
            -- local Container = self.Container;

            assert(Info.Default, 'AddColorPicker: Missing default value.');

            local ColorPicker = {
                Value = Info.Default;
                Transparency = Info.Transparency or 0;
                Type = 'ColorPicker';
                Title = type(Info.Title) == 'string' and Info.Title or 'Color picker',
                Callback = Info.Callback or function(Color) end;
            };

            function ColorPicker:SetHSVFromRGB(Color)
                local H, S, V = Color3.toHSV(Color);

                ColorPicker.Hue = H;
                ColorPicker.Sat = S;
                ColorPicker.Vib = V;
            end;

            ColorPicker:SetHSVFromRGB(ColorPicker.Value);

            local DisplayFrame = Library:Create('Frame', {
                BackgroundColor3 = ColorPicker.Value;
                BorderColor3 = Library:GetDarkerColor(ColorPicker.Value);
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(0, 28, 0, 14);
                ZIndex = 6;
                Parent = ToggleLabel;
            });

            -- Transparency image taken from https://github.com/matas3535/SplixPrivateDrawingLibrary/blob/main/Library.lua cus i'm lazy
            local CheckerFrame = Library:Create('ImageLabel', {
                BorderSizePixel = 0;
                Size = UDim2.new(0, 27, 0, 13);
                ZIndex = 5;
                Image = 'http://www.roblox.com/asset/?id=12977615774';
                Visible = not not Info.Transparency;
                Parent = DisplayFrame;
            });

            -- 1/16/23
            -- Rewrote this to be placed inside the Library ScreenGui
            -- There was some issue which caused RelativeOffset to be way off
            -- Thus the color picker would never show

            local PickerFrameOuter = Library:Create('Frame', {
                Name = 'Color';
                BackgroundColor3 = Color3.new(1, 1, 1);
                BorderColor3 = Color3.new(0, 0, 0);
                Position = UDim2.fromOffset(DisplayFrame.AbsolutePosition.X, DisplayFrame.AbsolutePosition.Y + 18),
                Size = UDim2.fromOffset(230, Info.Transparency and 271 or 253);
                Visible = false;
                ZIndex = 15;
                Parent = ScreenGui,
            });

            DisplayFrame:GetPropertyChangedSignal('AbsolutePosition'):Connect(function()
                PickerFrameOuter.Position = UDim2.fromOffset(DisplayFrame.AbsolutePosition.X, DisplayFrame.AbsolutePosition.Y + 18);
            end)

            local PickerFrameInner = Library:Create('Frame', {
                BackgroundColor3 = Library.BackgroundColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 16;
                Parent = PickerFrameOuter;
            });

            local Highlight = Library:Create('Frame', {
                BackgroundColor3 = Library.AccentColor;
                BorderSizePixel = 0;
                Size = UDim2.new(1, 0, 0, 2);
                ZIndex = 17;
                Parent = PickerFrameInner;
            });

            local SatVibMapOuter = Library:Create('Frame', {
                BorderColor3 = Color3.new(0, 0, 0);
                Position = UDim2.new(0, 4, 0, 25);
                Size = UDim2.new(0, 200, 0, 200);
                ZIndex = 17;
                Parent = PickerFrameInner;
            });

            local SatVibMapInner = Library:Create('Frame', {
                BackgroundColor3 = Library.BackgroundColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 18;
                Parent = SatVibMapOuter;
            });

            local SatVibMap = Library:Create('ImageLabel', {
                BorderSizePixel = 0;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 18;
                Image = 'rbxassetid://4155801252';
                Parent = SatVibMapInner;
            });

            local CursorOuter = Library:Create('ImageLabel', {
                AnchorPoint = Vector2.new(0.5, 0.5);
                Size = UDim2.new(0, 6, 0, 6);
                BackgroundTransparency = 1;
                Image = 'http://www.roblox.com/asset/?id=9619665977';
                ImageColor3 = Color3.new(0, 0, 0);
                ZIndex = 19;
                Parent = SatVibMap;
            });

            local CursorInner = Library:Create('ImageLabel', {
                Size = UDim2.new(0, CursorOuter.Size.X.Offset - 2, 0, CursorOuter.Size.Y.Offset - 2);
                Position = UDim2.new(0, 1, 0, 1);
                BackgroundTransparency = 1;
                Image = 'http://www.roblox.com/asset/?id=9619665977';
                ZIndex = 20;
                Parent = CursorOuter;
            })

            local HueSelectorOuter = Library:Create('Frame', {
                BorderColor3 = Color3.new(0, 0, 0);
                Position = UDim2.new(0, 208, 0, 25);
                Size = UDim2.new(0, 15, 0, 200);
                ZIndex = 17;
                Parent = PickerFrameInner;
            });

            local HueSelectorInner = Library:Create('Frame', {
                BackgroundColor3 = Color3.new(1, 1, 1);
                BorderSizePixel = 0;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 18;
                Parent = HueSelectorOuter;
            });

            local HueCursor = Library:Create('Frame', { 
                BackgroundColor3 = Color3.new(1, 1, 1);
                AnchorPoint = Vector2.new(0, 0.5);
                BorderColor3 = Color3.new(0, 0, 0);
                Size = UDim2.new(1, 0, 0, 1);
                ZIndex = 18;
                Parent = HueSelectorInner;
            });

            local HueBoxOuter = Library:Create('Frame', {
                BorderColor3 = Color3.new(0, 0, 0);
                Position = UDim2.fromOffset(4, 228),
                Size = UDim2.new(0.5, -6, 0, 20),
                ZIndex = 18,
                Parent = PickerFrameInner;
            });

            local HueBoxInner = Library:Create('Frame', {
                BackgroundColor3 = Library.MainColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 18,
                Parent = HueBoxOuter;
            });

            Library:Create('UIGradient', {
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
                    ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212))
                });
                Rotation = 90;
                Parent = HueBoxInner;
            });

            local HueBox = Library:Create('TextBox', {
                BackgroundTransparency = 1;
                Position = UDim2.new(0, 5, 0, 0);
                Size = UDim2.new(1, -5, 1, 0);
                Font = Library.Font;
                PlaceholderColor3 = Color3.fromRGB(190, 190, 190);
                PlaceholderText = 'Hex color',
                Text = '#FFFFFF',
                TextColor3 = Library.FontColor;
                TextSize = 14;
                TextStrokeTransparency = 0;
                TextXAlignment = Enum.TextXAlignment.Left;
                ZIndex = 20,
                Parent = HueBoxInner;
            });

            Library:ApplyTextStroke(HueBox);

            local RgbBoxBase = Library:Create(HueBoxOuter:Clone(), {
                Position = UDim2.new(0.5, 2, 0, 228),
                Size = UDim2.new(0.5, -6, 0, 20),
                Parent = PickerFrameInner
            });

            local RgbBox = Library:Create(RgbBoxBase.Frame:FindFirstChild('TextBox'), {
                Text = '255, 255, 255',
                PlaceholderText = 'RGB color',
                TextColor3 = Library.FontColor
            });

            local TransparencyBoxOuter, TransparencyBoxInner, TransparencyCursor;
            
            if Info.Transparency then 
                TransparencyBoxOuter = Library:Create('Frame', {
                    BorderColor3 = Color3.new(0, 0, 0);
                    Position = UDim2.fromOffset(4, 251);
                    Size = UDim2.new(1, -8, 0, 15);
                    ZIndex = 19;
                    Parent = PickerFrameInner;
                });

                TransparencyBoxInner = Library:Create('Frame', {
                    BackgroundColor3 = ColorPicker.Value;
                    BorderColor3 = Library.OutlineColor;
                    BorderMode = Enum.BorderMode.Inset;
                    Size = UDim2.new(1, 0, 1, 0);
                    ZIndex = 19;
                    Parent = TransparencyBoxOuter;
                });

                Library:AddToRegistry(TransparencyBoxInner, { BorderColor3 = 'OutlineColor' });

                Library:Create('ImageLabel', {
                    BackgroundTransparency = 1;
                    Size = UDim2.new(1, 0, 1, 0);
                    Image = 'http://www.roblox.com/asset/?id=12978095818';
                    ZIndex = 20;
                    Parent = TransparencyBoxInner;
                });

                TransparencyCursor = Library:Create('Frame', { 
                    BackgroundColor3 = Color3.new(1, 1, 1);
                    AnchorPoint = Vector2.new(0.5, 0);
                    BorderColor3 = Color3.new(0, 0, 0);
                    Size = UDim2.new(0, 1, 1, 0);
                    ZIndex = 21;
                    Parent = TransparencyBoxInner;
                });
            end;

            local DisplayLabel = Library:CreateLabel({
                Size = UDim2.new(1, 0, 0, 14);
                Position = UDim2.fromOffset(5, 5);
                TextXAlignment = Enum.TextXAlignment.Left;
                TextSize = 14;
                Text = ColorPicker.Title,--Info.Default;
                TextWrapped = false;
                ZIndex = 16;
                Parent = PickerFrameInner;
            });


            local ContextMenu = {}
            do
                ContextMenu.Options = {}
                ContextMenu.Container = Library:Create('Frame', {
                    BorderColor3 = Color3.new(),
                    ZIndex = 14,

                    Visible = false,
                    Parent = ScreenGui
                })

                ContextMenu.Inner = Library:Create('Frame', {
                    BackgroundColor3 = Library.BackgroundColor;
                    BorderColor3 = Library.OutlineColor;
                    BorderMode = Enum.BorderMode.Inset;
                    Size = UDim2.fromScale(1, 1);
                    ZIndex = 15;
                    Parent = ContextMenu.Container;
                });

                Library:Create('UIListLayout', {
                    Name = 'Layout',
                    FillDirection = Enum.FillDirection.Vertical;
                    SortOrder = Enum.SortOrder.LayoutOrder;
                    Parent = ContextMenu.Inner;
                });

                Library:Create('UIPadding', {
                    Name = 'Padding',
                    PaddingLeft = UDim.new(0, 4),
                    Parent = ContextMenu.Inner,
                });

                local function updateMenuPosition()
                    ContextMenu.Container.Position = UDim2.fromOffset(
                        (DisplayFrame.AbsolutePosition.X + DisplayFrame.AbsoluteSize.X) + 4,
                        DisplayFrame.AbsolutePosition.Y + 1
                    )
                end

                local function updateMenuSize()
                    local menuWidth = 60
                    for i, label in next, ContextMenu.Inner:GetChildren() do
                        if label:IsA('TextLabel') then
                            menuWidth = math.max(menuWidth, label.TextBounds.X)
                        end
                    end

                    ContextMenu.Container.Size = UDim2.fromOffset(
                        menuWidth + 8,
                        ContextMenu.Inner.Layout.AbsoluteContentSize.Y + 4
                    )
                end

                DisplayFrame:GetPropertyChangedSignal('AbsolutePosition'):Connect(updateMenuPosition)
                ContextMenu.Inner.Layout:GetPropertyChangedSignal('AbsoluteContentSize'):Connect(updateMenuSize)

                task.spawn(updateMenuPosition)
                task.spawn(updateMenuSize)

                Library:AddToRegistry(ContextMenu.Inner, {
                    BackgroundColor3 = 'BackgroundColor';
                    BorderColor3 = 'OutlineColor';
                });

                function ContextMenu:Show()
                    self.Container.Visible = true
                end

                function ContextMenu:Hide()
                    self.Container.Visible = false
                end

                function ContextMenu:AddOption(Str, Callback)
                    if type(Callback) ~= 'function' then
                        Callback = function() end
                    end

                    local Button = Library:CreateLabel({
                        Active = false;
                        Size = UDim2.new(1, 0, 0, 15);
                        TextSize = 13;
                        Text = Str;
                        ZIndex = 16;
                        Parent = self.Inner;
                        TextXAlignment = Enum.TextXAlignment.Left,
                    });

                    Library:OnHighlight(Button, Button, 
                        { TextColor3 = 'AccentColor' },
                        { TextColor3 = 'FontColor' }
                    );

                    Button.InputBegan:Connect(function(Input)
                        if Input.UserInputType ~= Enum.UserInputType.MouseButton1 then
                            return
                        end

                        Callback()
                    end)
                end

                ContextMenu:AddOption('Copy color', function()
                    Library.ColorClipboard = ColorPicker.Value
                    Library:Notify('Copied color!', 2)
                end)

                ContextMenu:AddOption('Paste color', function()
                    if not Library.ColorClipboard then
                        return Library:Notify('You have not copied a color!', 2)
                    end
                    ColorPicker:SetValueRGB(Library.ColorClipboard)
                end)


                ContextMenu:AddOption('Copy HEX', function()
                    pcall(setclipboard, ColorPicker.Value:ToHex())
                    Library:Notify('Copied hex code to clipboard!', 2)
                end)

                ContextMenu:AddOption('Copy RGB', function()
                    pcall(setclipboard, table.concat({ math.floor(ColorPicker.Value.R * 255), math.floor(ColorPicker.Value.G * 255), math.floor(ColorPicker.Value.B * 255) }, ', '))
                    Library:Notify('Copied RGB values to clipboard!', 2)
                end)

            end

            Library:AddToRegistry(PickerFrameInner, { BackgroundColor3 = 'BackgroundColor'; BorderColor3 = 'OutlineColor'; });
            Library:AddToRegistry(Highlight, { BackgroundColor3 = 'AccentColor'; });
            Library:AddToRegistry(SatVibMapInner, { BackgroundColor3 = 'BackgroundColor'; BorderColor3 = 'OutlineColor'; });

            Library:AddToRegistry(HueBoxInner, { BackgroundColor3 = 'MainColor'; BorderColor3 = 'OutlineColor'; });
            Library:AddToRegistry(RgbBoxBase.Frame, { BackgroundColor3 = 'MainColor'; BorderColor3 = 'OutlineColor'; });
            Library:AddToRegistry(RgbBox, { TextColor3 = 'FontColor', });
            Library:AddToRegistry(HueBox, { TextColor3 = 'FontColor', });

            local SequenceTable = {};

            for Hue = 0, 1, 0.1 do
                table.insert(SequenceTable, ColorSequenceKeypoint.new(Hue, Color3.fromHSV(Hue, 1, 1)));
            end;

            local HueSelectorGradient = Library:Create('UIGradient', {
                Color = ColorSequence.new(SequenceTable);
                Rotation = 90;
                Parent = HueSelectorInner;
            });

            HueBox.FocusLost:Connect(function(enter)
                if enter then
                    local success, result = pcall(Color3.fromHex, HueBox.Text)
                    if success and typeof(result) == 'Color3' then
                        ColorPicker.Hue, ColorPicker.Sat, ColorPicker.Vib = Color3.toHSV(result)
                    end
                end

                ColorPicker:Display()
            end)

            RgbBox.FocusLost:Connect(function(enter)
                if enter then
                    local r, g, b = RgbBox.Text:match('(%d+),%s*(%d+),%s*(%d+)')
                    if r and g and b then
                        ColorPicker.Hue, ColorPicker.Sat, ColorPicker.Vib = Color3.toHSV(Color3.fromRGB(r, g, b))
                    end
                end

                ColorPicker:Display()
            end)

            function ColorPicker:Display()
                ColorPicker.Value = Color3.fromHSV(ColorPicker.Hue, ColorPicker.Sat, ColorPicker.Vib);
                SatVibMap.BackgroundColor3 = Color3.fromHSV(ColorPicker.Hue, 1, 1);

                Library:Create(DisplayFrame, {
                    BackgroundColor3 = ColorPicker.Value;
                    BackgroundTransparency = ColorPicker.Transparency;
                    BorderColor3 = Library:GetDarkerColor(ColorPicker.Value);
                });

                if TransparencyBoxInner then
                    TransparencyBoxInner.BackgroundColor3 = ColorPicker.Value;
                    TransparencyCursor.Position = UDim2.new(1 - ColorPicker.Transparency, 0, 0, 0);
                end;

                CursorOuter.Position = UDim2.new(ColorPicker.Sat, 0, 1 - ColorPicker.Vib, 0);
                HueCursor.Position = UDim2.new(0, 0, ColorPicker.Hue, 0);

                HueBox.Text = '#' .. ColorPicker.Value:ToHex()
                RgbBox.Text = table.concat({ math.floor(ColorPicker.Value.R * 255), math.floor(ColorPicker.Value.G * 255), math.floor(ColorPicker.Value.B * 255) }, ', ')

                Library:SafeCallback(ColorPicker.Callback, ColorPicker.Value);
                Library:SafeCallback(ColorPicker.Changed, ColorPicker.Value);
            end;

            function ColorPicker:OnChanged(Func)
                ColorPicker.Changed = Func;
                Func(ColorPicker.Value)
            end;

            function ColorPicker:Show()
                for Frame, Val in next, Library.OpenedFrames do
                    if Frame.Name == 'Color' then
                        Frame.Visible = false;
                        Library.OpenedFrames[Frame] = nil;
                    end;
                end;

                PickerFrameOuter.Visible = true;
                Library.OpenedFrames[PickerFrameOuter] = true;
            end;

            function ColorPicker:Hide()
                PickerFrameOuter.Visible = false;
                Library.OpenedFrames[PickerFrameOuter] = nil;
            end;

            function ColorPicker:SetValue(HSV, Transparency)
                local Color = Color3.fromHSV(HSV[1], HSV[2], HSV[3]);

                ColorPicker.Transparency = Transparency or 0;
                ColorPicker:SetHSVFromRGB(Color);
                ColorPicker:Display();
            end;

            function ColorPicker:SetValueRGB(Color, Transparency)
                ColorPicker.Transparency = Transparency or 0;
                ColorPicker:SetHSVFromRGB(Color);
                ColorPicker:Display();
            end;

            SatVibMap.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                    while InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                        local MinX = SatVibMap.AbsolutePosition.X;
                        local MaxX = MinX + SatVibMap.AbsoluteSize.X;
                        local MouseX = math.clamp(Mouse.X, MinX, MaxX);

                        local MinY = SatVibMap.AbsolutePosition.Y;
                        local MaxY = MinY + SatVibMap.AbsoluteSize.Y;
                        local MouseY = math.clamp(Mouse.Y, MinY, MaxY);

                        ColorPicker.Sat = (MouseX - MinX) / (MaxX - MinX);
                        ColorPicker.Vib = 1 - ((MouseY - MinY) / (MaxY - MinY));
                        ColorPicker:Display();

                        RenderStepped:Wait();
                    end;

                    Library.SliderDragging = false;
                    Library:AttemptSave();
                end;
            end);

            HueSelectorInner.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                    while InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                        local MinY = HueSelectorInner.AbsolutePosition.Y;
                        local MaxY = MinY + HueSelectorInner.AbsoluteSize.Y;
                        local MouseY = math.clamp(Mouse.Y, MinY, MaxY);

                        ColorPicker.Hue = ((MouseY - MinY) / (MaxY - MinY));
                        ColorPicker:Display();

                        RenderStepped:Wait();
                    end;

                    Library.SliderDragging = false;
                    Library:AttemptSave();
                end;
            end);

            DisplayFrame.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                    if PickerFrameOuter.Visible then
                        ColorPicker:Hide()
                    else
                        ContextMenu:Hide()
                        ColorPicker:Show()
                    end;
                elseif Input.UserInputType == Enum.UserInputType.MouseButton2 and not Library:MouseIsOverOpenedFrame() then
                    ContextMenu:Show()
                    ColorPicker:Hide()
                end
            end);

            if TransparencyBoxInner then
                TransparencyBoxInner.InputBegan:Connect(function(Input)
                    if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                        while InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                            local MinX = TransparencyBoxInner.AbsolutePosition.X;
                            local MaxX = MinX + TransparencyBoxInner.AbsoluteSize.X;
                            local MouseX = math.clamp(Mouse.X, MinX, MaxX);

                            ColorPicker.Transparency = 1 - ((MouseX - MinX) / (MaxX - MinX));

                            ColorPicker:Display();

                            RenderStepped:Wait();
                        end;

                        Library:AttemptSave();
                    end;
                end);
            end;

            Library:GiveSignal(InputService.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                    local AbsPos, AbsSize = PickerFrameOuter.AbsolutePosition, PickerFrameOuter.AbsoluteSize;

                    if Mouse.X < AbsPos.X or Mouse.X > AbsPos.X + AbsSize.X
                        or Mouse.Y < (AbsPos.Y - 20 - 1) or Mouse.Y > AbsPos.Y + AbsSize.Y then

                        ColorPicker:Hide();
                    end;

                    if not Library:IsMouseOverFrame(ContextMenu.Container) then
                        ContextMenu:Hide()
                    end
                end;

                if Input.UserInputType == Enum.UserInputType.MouseButton2 and ContextMenu.Container.Visible then
                    if not Library:IsMouseOverFrame(ContextMenu.Container) and not Library:IsMouseOverFrame(DisplayFrame) then
                        ContextMenu:Hide()
                    end
                end
            end))

            ColorPicker:Display();
            ColorPicker.DisplayFrame = DisplayFrame

            Options[Idx] = ColorPicker;

            return self;
        end;

        function Funcs:AddKeyPicker(Idx, Info)
            local ParentObj = self;
            local ToggleLabel = self.TextLabel;
            local Container = self.Container;

            assert(Info.Default, 'AddKeyPicker: Missing default value.');

            local KeyPicker = {
                Value = Info.Default;
                Toggled = false;
                Mode = Info.Mode or 'Toggle'; -- Always, Toggle, Hold
                Type = 'KeyPicker';
                Callback = Info.Callback or function(Value) end;
                ChangedCallback = Info.ChangedCallback or function(New) end;

                SyncToggleState = Info.SyncToggleState or false;
            };

            if KeyPicker.SyncToggleState then
                Info.Modes = { 'Toggle' }
                Info.Mode = 'Toggle'
            end

            local PickOuter = Library:Create('Frame', {
                BackgroundColor3 = Color3.new(0, 0, 0);
                BorderColor3 = Color3.new(0, 0, 0);
                Size = UDim2.new(0, 28, 0, 15);
                ZIndex = 6;
                Parent = ToggleLabel;
            });

            local PickInner = Library:Create('Frame', {
                BackgroundColor3 = Library.BackgroundColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 7;
                Parent = PickOuter;
            });

            Library:AddToRegistry(PickInner, {
                BackgroundColor3 = 'BackgroundColor';
                BorderColor3 = 'OutlineColor';
            });

            local DisplayLabel = Library:CreateLabel({
                Size = UDim2.new(1, 0, 1, 0);
                TextSize = 13;
                Text = Info.Default;
                TextWrapped = true;
                ZIndex = 8;
                Parent = PickInner;
            });

            local ModeSelectOuter = Library:Create('Frame', {
                BorderColor3 = Color3.new(0, 0, 0);
                Position = UDim2.fromOffset(ToggleLabel.AbsolutePosition.X + ToggleLabel.AbsoluteSize.X + 4, ToggleLabel.AbsolutePosition.Y + 1);
                Size = UDim2.new(0, 60, 0, 45 + 2);
                Visible = false;
                ZIndex = 14;
                Parent = ScreenGui;
            });

            ToggleLabel:GetPropertyChangedSignal('AbsolutePosition'):Connect(function()
                ModeSelectOuter.Position = UDim2.fromOffset(ToggleLabel.AbsolutePosition.X + ToggleLabel.AbsoluteSize.X + 4, ToggleLabel.AbsolutePosition.Y + 1);
            end);

            local ModeSelectInner = Library:Create('Frame', {
                BackgroundColor3 = Library.BackgroundColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 15;
                Parent = ModeSelectOuter;
            });

            Library:AddToRegistry(ModeSelectInner, {
                BackgroundColor3 = 'BackgroundColor';
                BorderColor3 = 'OutlineColor';
            });

            Library:Create('UIListLayout', {
                FillDirection = Enum.FillDirection.Vertical;
                SortOrder = Enum.SortOrder.LayoutOrder;
                Parent = ModeSelectInner;
            });

            local ContainerLabel = Library:CreateLabel({
                TextXAlignment = Enum.TextXAlignment.Left;
                Size = UDim2.new(1, 0, 0, 18);
                TextSize = 13;
                Visible = false;
                ZIndex = 110;
                Parent = Library.KeybindContainer;
            },  true);

            local Modes = Info.Modes or { 'Always', 'Toggle', 'Hold' };
            local ModeButtons = {};

            for Idx, Mode in next, Modes do
                local ModeButton = {};

                local Label = Library:CreateLabel({
                    Active = false;
                    Size = UDim2.new(1, 0, 0, 15);
                    TextSize = 13;
                    Text = Mode;
                    ZIndex = 16;
                    Parent = ModeSelectInner;
                });

                function ModeButton:Select()
                    for _, Button in next, ModeButtons do
                        Button:Deselect();
                    end;

                    KeyPicker.Mode = Mode;

                    Label.TextColor3 = Library.AccentColor;
                    Library.RegistryMap[Label].Properties.TextColor3 = 'AccentColor';

                    ModeSelectOuter.Visible = false;
                end;

                function ModeButton:Deselect()
                    KeyPicker.Mode = nil;

                    Label.TextColor3 = Library.FontColor;
                    Library.RegistryMap[Label].Properties.TextColor3 = 'FontColor';
                end;

                Label.InputBegan:Connect(function(Input)
                    if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                        ModeButton:Select();
                        Library:AttemptSave();
                    end;
                end);

                if Mode == KeyPicker.Mode then
                    ModeButton:Select();
                end;

                ModeButtons[Mode] = ModeButton;
            end;

            function KeyPicker:Update()
                if Info.NoUI then
                    return;
                end;

                local State = KeyPicker:GetState();

                ContainerLabel.Text = string.format('[%s] %s (%s)', KeyPicker.Value, Info.Text, KeyPicker.Mode);

                ContainerLabel.Visible = true;
                ContainerLabel.TextColor3 = State and Library.AccentColor or Library.FontColor;

                Library.RegistryMap[ContainerLabel].Properties.TextColor3 = State and 'AccentColor' or 'FontColor';

                local YSize = 0
                local XSize = 0

                for _, Label in next, Library.KeybindContainer:GetChildren() do
                    if Label:IsA('TextLabel') and Label.Visible then
                        YSize = YSize + 18;
                        if (Label.TextBounds.X > XSize) then
                            XSize = Label.TextBounds.X
                        end
                    end;
                end;

                Library.KeybindFrame.Size = UDim2.new(0, math.max(XSize + 10, 210), 0, YSize + 23)
            end;

            function KeyPicker:GetState()
                if KeyPicker.Mode == 'Always' then
                    return true;
                elseif KeyPicker.Mode == 'Hold' then
                    if KeyPicker.Value == 'None' then
                        return false;
                    end

                    local Key = KeyPicker.Value;

                    if Key == 'MB1' or Key == 'MB2' then
                        return Key == 'MB1' and InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
                            or Key == 'MB2' and InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2);
                    else
                        return InputService:IsKeyDown(Enum.KeyCode[KeyPicker.Value]);
                    end;
                else
                    return KeyPicker.Toggled;
                end;
            end;

            function KeyPicker:SetValue(Data)
                local Key, Mode = Data[1], Data[2];
                DisplayLabel.Text = Key;
                KeyPicker.Value = Key;
                ModeButtons[Mode]:Select();
                KeyPicker:Update();
            end;

            function KeyPicker:OnClick(Callback)
                KeyPicker.Clicked = Callback
            end

            function KeyPicker:OnChanged(Callback)
                KeyPicker.Changed = Callback
                Callback(KeyPicker.Value)
            end

            if ParentObj.Addons then
                table.insert(ParentObj.Addons, KeyPicker)
            end

            function KeyPicker:DoClick()
                if ParentObj.Type == 'Toggle' and KeyPicker.SyncToggleState then
                    ParentObj:SetValue(not ParentObj.Value)
                end

                Library:SafeCallback(KeyPicker.Callback, KeyPicker.Toggled)
                Library:SafeCallback(KeyPicker.Clicked, KeyPicker.Toggled)
            end

            local Picking = false;

            PickOuter.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                    Picking = true;

                    DisplayLabel.Text = '';

                    local Break;
                    local Text = '';

                    task.spawn(function()
                        while (not Break) do
                            if Text == '...' then
                                Text = '';
                            end;

                            Text = Text .. '.';
                            DisplayLabel.Text = Text;

                            wait(0.4);
                        end;
                    end);

                    wait(0.2);

                    local Event;
                    Event = InputService.InputBegan:Connect(function(Input)
                        local Key;

                        if Input.UserInputType == Enum.UserInputType.Keyboard then
                            Key = Input.KeyCode.Name;
                        elseif Input.UserInputType == Enum.UserInputType.MouseButton1 then
                            Key = 'MB1';
                        elseif Input.UserInputType == Enum.UserInputType.MouseButton2 then
                            Key = 'MB2';
                        end;

                        Break = true;
                        Picking = false;

                        DisplayLabel.Text = Key;
                        KeyPicker.Value = Key;

                        Library:SafeCallback(KeyPicker.ChangedCallback, Input.KeyCode or Input.UserInputType)
                        Library:SafeCallback(KeyPicker.Changed, Input.KeyCode or Input.UserInputType)

                        Library:AttemptSave();

                        Event:Disconnect();
                    end);
                elseif Input.UserInputType == Enum.UserInputType.MouseButton2 and not Library:MouseIsOverOpenedFrame() then
                    ModeSelectOuter.Visible = true;
                end;
            end);

            Library:GiveSignal(InputService.InputBegan:Connect(function(Input)
                if (not Picking) then
                    if KeyPicker.Mode == 'Toggle' then
                        local Key = KeyPicker.Value;

                        if Key == 'MB1' or Key == 'MB2' then
                            if Key == 'MB1' and Input.UserInputType == Enum.UserInputType.MouseButton1
                            or Key == 'MB2' and Input.UserInputType == Enum.UserInputType.MouseButton2 then
                                KeyPicker.Toggled = not KeyPicker.Toggled
                                KeyPicker:DoClick()
                            end;
                        elseif Input.UserInputType == Enum.UserInputType.Keyboard then
                            if Input.KeyCode.Name == Key then
                                KeyPicker.Toggled = not KeyPicker.Toggled;
                                KeyPicker:DoClick()
                            end;
                        end;
                    end;

                    KeyPicker:Update();
                end;

                if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                    local AbsPos, AbsSize = ModeSelectOuter.AbsolutePosition, ModeSelectOuter.AbsoluteSize;

                    if Mouse.X < AbsPos.X or Mouse.X > AbsPos.X + AbsSize.X
                        or Mouse.Y < (AbsPos.Y - 20 - 1) or Mouse.Y > AbsPos.Y + AbsSize.Y then

                        ModeSelectOuter.Visible = false;
                    end;
                end;
            end))

            Library:GiveSignal(InputService.InputEnded:Connect(function(Input)
                if (not Picking) then
                    KeyPicker:Update();
                end;
            end))

            KeyPicker:Update();

            Options[Idx] = KeyPicker;

            return self;
        end;

        BaseAddons.__index = Funcs;
        BaseAddons.__namecall = function(Table, Key, ...)
            return Funcs[Key](...);
        end;
    end;

    local BaseGroupbox = {};

    do
        local Funcs = {};

        function Funcs:AddBlank(Size)
            local Groupbox = self;
            local Container = Groupbox.Container;

            Library:Create('Frame', {
                BackgroundTransparency = 1;
                Size = UDim2.new(1, 0, 0, Size);
                ZIndex = 1;
                Parent = Container;
            });
        end;

        function Funcs:AddLabel(Text, DoesWrap)
            local Label = {};

            local Groupbox = self;
            local Container = Groupbox.Container;

            local TextLabel = Library:CreateLabel({
                Size = UDim2.new(1, -4, 0, 15);
                TextSize = 14;
                Text = Text;
                TextWrapped = DoesWrap or false,
                TextXAlignment = Enum.TextXAlignment.Left;
                ZIndex = 5;
                Parent = Container;
            });

            if DoesWrap then
                local Y = select(2, Library:GetTextBounds(Text, Library.Font, 14, Vector2.new(TextLabel.AbsoluteSize.X, math.huge)))
                TextLabel.Size = UDim2.new(1, -4, 0, Y)
            else
                Library:Create('UIListLayout', {
                    Padding = UDim.new(0, 4);
                    FillDirection = Enum.FillDirection.Horizontal;
                    HorizontalAlignment = Enum.HorizontalAlignment.Right;
                    SortOrder = Enum.SortOrder.LayoutOrder;
                    Parent = TextLabel;
                });
            end

            Label.TextLabel = TextLabel;
            Label.Container = Container;

            function Label:SetText(Text)
                TextLabel.Text = Text

                if DoesWrap then
                    local Y = select(2, Library:GetTextBounds(Text, Library.Font, 14, Vector2.new(TextLabel.AbsoluteSize.X, math.huge)))
                    TextLabel.Size = UDim2.new(1, -4, 0, Y)
                end

                Groupbox:Resize();
            end

            if (not DoesWrap) then
                setmetatable(Label, BaseAddons);
            end

            Groupbox:AddBlank(5);
            Groupbox:Resize();

            return Label;
        end;

        function Funcs:AddButton(...)
            -- TODO: Eventually redo this
            local Button = {};
            local function ProcessButtonParams(Class, Obj, ...)
                local Props = select(1, ...)
                if type(Props) == 'table' then
                    Obj.Text = Props.Text
                    Obj.Func = Props.Func
                    Obj.DoubleClick = Props.DoubleClick
                    Obj.Tooltip = Props.Tooltip
                else
                    Obj.Text = select(1, ...)
                    Obj.Func = select(2, ...)
                end

                assert(type(Obj.Func) == 'function', 'AddButton: `Func` callback is missing.');
            end

            ProcessButtonParams('Button', Button, ...)

            local Groupbox = self;
            local Container = Groupbox.Container;

            local function CreateBaseButton(Button)
                local Outer = Library:Create('Frame', {
                    BackgroundColor3 = Color3.new(0, 0, 0);
                    BorderColor3 = Color3.new(0, 0, 0);
                    Size = UDim2.new(1, -4, 0, 20);
                    ZIndex = 5;
                });

                local Inner = Library:Create('Frame', {
                    BackgroundColor3 = Library.MainColor;
                    BorderColor3 = Library.OutlineColor;
                    BorderMode = Enum.BorderMode.Inset;
                    Size = UDim2.new(1, 0, 1, 0);
                    ZIndex = 6;
                    Parent = Outer;
                });

                local Label = Library:CreateLabel({
                    Size = UDim2.new(1, 0, 1, 0);
                    TextSize = 14;
                    Text = Button.Text;
                    ZIndex = 6;
                    Parent = Inner;
                });

                Library:Create('UIGradient', {
                    Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
                        ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212))
                    });
                    Rotation = 90;
                    Parent = Inner;
                });

                Library:AddToRegistry(Outer, {
                    BorderColor3 = 'Black';
                });

                Library:AddToRegistry(Inner, {
                    BackgroundColor3 = 'MainColor';
                    BorderColor3 = 'OutlineColor';
                });

                Library:OnHighlight(Outer, Outer,
                    { BorderColor3 = 'AccentColor' },
                    { BorderColor3 = 'Black' }
                );

                return Outer, Inner, Label
            end

            local function InitEvents(Button)
                local function WaitForEvent(event, timeout, validator)
                    local bindable = Instance.new('BindableEvent')
                    local connection = event:Once(function(...)

                        if type(validator) == 'function' and validator(...) then
                            bindable:Fire(true)
                        else
                            bindable:Fire(false)
                        end
                    end)
                    task.delay(timeout, function()
                        connection:disconnect()
                        bindable:Fire(false)
                    end)
                    return bindable.Event:Wait()
                end

                local function ValidateClick(Input)
                    if Library:MouseIsOverOpenedFrame() then
                        return false
                    end

                    if Input.UserInputType ~= Enum.UserInputType.MouseButton1 then
                        return false
                    end

                    return true
                end

                Button.Outer.InputBegan:Connect(function(Input)
                    if not ValidateClick(Input) then return end
                    if Button.Locked then return end

                    if Button.DoubleClick then
                        Library:RemoveFromRegistry(Button.Label)
                        Library:AddToRegistry(Button.Label, { TextColor3 = 'AccentColor' })

                        Button.Label.TextColor3 = Library.AccentColor
                        Button.Label.Text = 'Are you sure?'
                        Button.Locked = true

                        local clicked = WaitForEvent(Button.Outer.InputBegan, 0.5, ValidateClick)

                        Library:RemoveFromRegistry(Button.Label)
                        Library:AddToRegistry(Button.Label, { TextColor3 = 'FontColor' })

                        Button.Label.TextColor3 = Library.FontColor
                        Button.Label.Text = Button.Text
                        task.defer(rawset, Button, 'Locked', false)

                        if clicked then
                            Library:SafeCallback(Button.Func)
                        end

                        return
                    end

                    Library:SafeCallback(Button.Func);
                end)
            end

            Button.Outer, Button.Inner, Button.Label = CreateBaseButton(Button)
            Button.Outer.Parent = Container

            InitEvents(Button)

            function Button:AddTooltip(tooltip)
                if type(tooltip) == 'string' then
                    Library:AddToolTip(tooltip, self.Outer)
                end
                return self
            end


            function Button:AddButton(...)
                local SubButton = {}

                ProcessButtonParams('SubButton', SubButton, ...)

                self.Outer.Size = UDim2.new(0.5, -2, 0, 20)

                SubButton.Outer, SubButton.Inner, SubButton.Label = CreateBaseButton(SubButton)

                SubButton.Outer.Position = UDim2.new(1, 3, 0, 0)
                SubButton.Outer.Size = UDim2.fromOffset(self.Outer.AbsoluteSize.X - 2, self.Outer.AbsoluteSize.Y)
                SubButton.Outer.Parent = self.Outer

                function SubButton:AddTooltip(tooltip)
                    if type(tooltip) == 'string' then
                        Library:AddToolTip(tooltip, self.Outer)
                    end
                    return SubButton
                end

                if type(SubButton.Tooltip) == 'string' then
                    SubButton:AddTooltip(SubButton.Tooltip)
                end

                InitEvents(SubButton)
                return SubButton
            end

            if type(Button.Tooltip) == 'string' then
                Button:AddTooltip(Button.Tooltip)
            end

            Groupbox:AddBlank(5);
            Groupbox:Resize();

            return Button;
        end;

        function Funcs:AddDivider()
            local Groupbox = self;
            local Container = self.Container

            local Divider = {
                Type = 'Divider',
            }

            Groupbox:AddBlank(2);
            local DividerOuter = Library:Create('Frame', {
                BackgroundColor3 = Color3.new(0, 0, 0);
                BorderColor3 = Color3.new(0, 0, 0);
                Size = UDim2.new(1, -4, 0, 5);
                ZIndex = 5;
                Parent = Container;
            });

            local DividerInner = Library:Create('Frame', {
                BackgroundColor3 = Library.MainColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 6;
                Parent = DividerOuter;
            });

            Library:AddToRegistry(DividerOuter, {
                BorderColor3 = 'Black';
            });

            Library:AddToRegistry(DividerInner, {
                BackgroundColor3 = 'MainColor';
                BorderColor3 = 'OutlineColor';
            });

            Groupbox:AddBlank(9);
            Groupbox:Resize();
        end

        function Funcs:AddInput(Idx, Info)
            assert(Info.Text, 'AddInput: Missing `Text` string.')

            local Textbox = {
                Value = Info.Default or '';
                Numeric = Info.Numeric or false;
                Finished = Info.Finished or false;
                Type = 'Input';
                Callback = Info.Callback or function(Value) end;
            };

            local Groupbox = self;
            local Container = Groupbox.Container;

            local InputLabel = Library:CreateLabel({
                Size = UDim2.new(1, 0, 0, 15);
                TextSize = 14;
                Text = Info.Text;
                TextXAlignment = Enum.TextXAlignment.Left;
                ZIndex = 5;
                Parent = Container;
            });

            Groupbox:AddBlank(1);

            local TextBoxOuter = Library:Create('Frame', {
                BackgroundColor3 = Color3.new(0, 0, 0);
                BorderColor3 = Color3.new(0, 0, 0);
                Size = UDim2.new(1, -4, 0, 20);
                ZIndex = 5;
                Parent = Container;
            });

            local TextBoxInner = Library:Create('Frame', {
                BackgroundColor3 = Library.MainColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 6;
                Parent = TextBoxOuter;
            });

            Library:AddToRegistry(TextBoxInner, {
                BackgroundColor3 = 'MainColor';
                BorderColor3 = 'OutlineColor';
            });

            Library:OnHighlight(TextBoxOuter, TextBoxOuter,
                { BorderColor3 = 'AccentColor' },
                { BorderColor3 = 'Black' }
            );

            if type(Info.Tooltip) == 'string' then
                Library:AddToolTip(Info.Tooltip, TextBoxOuter)
            end

            Library:Create('UIGradient', {
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
                    ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212))
                });
                Rotation = 90;
                Parent = TextBoxInner;
            });

            local Container = Library:Create('Frame', {
                BackgroundTransparency = 1;
                ClipsDescendants = true;

                Position = UDim2.new(0, 5, 0, 0);
                Size = UDim2.new(1, -5, 1, 0);

                ZIndex = 7;
                Parent = TextBoxInner;
            })

            local Box = Library:Create('TextBox', {
                BackgroundTransparency = 1;

                Position = UDim2.fromOffset(0, 0),
                Size = UDim2.fromScale(5, 1),

                Font = Library.Font;
                PlaceholderColor3 = Color3.fromRGB(190, 190, 190);
                PlaceholderText = Info.Placeholder or '';

                Text = Info.Default or '';
                TextColor3 = Library.FontColor;
                TextSize = 14;
                TextStrokeTransparency = 0;
                TextXAlignment = Enum.TextXAlignment.Left;

                ZIndex = 7;
                Parent = Container;
            });

            Library:ApplyTextStroke(Box);

            function Textbox:SetValue(Text)
                if Info.MaxLength and #Text > Info.MaxLength then
                    Text = Text:sub(1, Info.MaxLength);
                end;

                if Textbox.Numeric then
                    if (not tonumber(Text)) and Text:len() > 0 then
                        Text = Textbox.Value
                    end
                end

                Textbox.Value = Text;
                Box.Text = Text;

                Library:SafeCallback(Textbox.Callback, Textbox.Value);
                Library:SafeCallback(Textbox.Changed, Textbox.Value);
            end;

            if Textbox.Finished then
                Box.FocusLost:Connect(function(enter)
                    if not enter then return end

                    Textbox:SetValue(Box.Text);
                    Library:AttemptSave();
                end)
            else
                Box:GetPropertyChangedSignal('Text'):Connect(function()
                    Textbox:SetValue(Box.Text);
                    Library:AttemptSave();
                end);
            end

            -- https://devforum.roblox.com/t/how-to-make-textboxes-follow-current-cursor-position/1368429/6
            -- thank you nicemike40 :)

            local function Update()
                local PADDING = 2
                local reveal = Container.AbsoluteSize.X

                if not Box:IsFocused() or Box.TextBounds.X <= reveal - 2 * PADDING then
                    -- we aren't focused, or we fit so be normal
                    Box.Position = UDim2.new(0, PADDING, 0, 0)
                else
                    -- we are focused and don't fit, so adjust position
                    local cursor = Box.CursorPosition
                    if cursor ~= -1 then
                        -- calculate pixel width of text from start to cursor
                        local subtext = string.sub(Box.Text, 1, cursor-1)
                        local width = TextService:GetTextSize(subtext, Box.TextSize, Box.Font, Vector2.new(math.huge, math.huge)).X

                        -- check if we're inside the box with the cursor
                        local currentCursorPos = Box.Position.X.Offset + width

                        -- adjust if necessary
                        if currentCursorPos < PADDING then
                            Box.Position = UDim2.fromOffset(PADDING-width, 0)
                        elseif currentCursorPos > reveal - PADDING - 1 then
                            Box.Position = UDim2.fromOffset(reveal-width-PADDING-1, 0)
                        end
                    end
                end
            end

            task.spawn(Update)

            Box:GetPropertyChangedSignal('Text'):Connect(Update)
            Box:GetPropertyChangedSignal('CursorPosition'):Connect(Update)
            Box.FocusLost:Connect(Update)
            Box.Focused:Connect(Update)

            Library:AddToRegistry(Box, {
                TextColor3 = 'FontColor';
            });

            function Textbox:OnChanged(Func)
                Textbox.Changed = Func;
                Func(Textbox.Value);
            end;

            Groupbox:AddBlank(5);
            Groupbox:Resize();

            Options[Idx] = Textbox;

            return Textbox;
        end;

        function Funcs:AddToggle(Idx, Info)
            assert(Info.Text, 'AddInput: Missing `Text` string.')

            local Toggle = {
                Value = Info.Default or false;
                Type = 'Toggle';

                Callback = Info.Callback or function(Value) end;
                Addons = {},
                Risky = Info.Risky,
            };

            local Groupbox = self;
            local Container = Groupbox.Container;

            local ToggleOuter = Library:Create('Frame', {
                BackgroundColor3 = Color3.new(0, 0, 0);
                BorderColor3 = Color3.new(0, 0, 0);
                Size = UDim2.new(0, 13, 0, 13);
                ZIndex = 5;
                Parent = Container;
            });

            Library:AddToRegistry(ToggleOuter, {
                BorderColor3 = 'Black';
            });

            local ToggleInner = Library:Create('Frame', {
                BackgroundColor3 = Library.MainColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 6;
                Parent = ToggleOuter;
            });

            Library:AddToRegistry(ToggleInner, {
                BackgroundColor3 = 'MainColor';
                BorderColor3 = 'OutlineColor';
            });

            local ToggleLabel = Library:CreateLabel({
                Size = UDim2.new(0, 216, 1, 0);
                Position = UDim2.new(1, 6, 0, 0);
                TextSize = 14;
                Text = Info.Text;
                TextXAlignment = Enum.TextXAlignment.Left;
                ZIndex = 6;
                Parent = ToggleInner;
            });

            Library:Create('UIListLayout', {
                Padding = UDim.new(0, 4);
                FillDirection = Enum.FillDirection.Horizontal;
                HorizontalAlignment = Enum.HorizontalAlignment.Right;
                SortOrder = Enum.SortOrder.LayoutOrder;
                Parent = ToggleLabel;
            });

            local ToggleRegion = Library:Create('Frame', {
                BackgroundTransparency = 1;
                Size = UDim2.new(0, 170, 1, 0);
                ZIndex = 8;
                Parent = ToggleOuter;
            });

            Library:OnHighlight(ToggleRegion, ToggleOuter,
                { BorderColor3 = 'AccentColor' },
                { BorderColor3 = 'Black' }
            );

            function Toggle:UpdateColors()
                Toggle:Display();
            end;

            if type(Info.Tooltip) == 'string' then
                Library:AddToolTip(Info.Tooltip, ToggleRegion)
            end

            function Toggle:Display()
                ToggleInner.BackgroundColor3 = Toggle.Value and Library.AccentColor or Library.MainColor;
                ToggleInner.BorderColor3 = Toggle.Value and Library.AccentColorDark or Library.OutlineColor;

                Library.RegistryMap[ToggleInner].Properties.BackgroundColor3 = Toggle.Value and 'AccentColor' or 'MainColor';
                Library.RegistryMap[ToggleInner].Properties.BorderColor3 = Toggle.Value and 'AccentColorDark' or 'OutlineColor';
            end;

            function Toggle:OnChanged(Func)
                Toggle.Changed = Func;
                Func(Toggle.Value);
            end;

            function Toggle:SetValue(Bool)
                Bool = (not not Bool);

                Toggle.Value = Bool;
                Toggle:Display();

                for _, Addon in next, Toggle.Addons do
                    if Addon.Type == 'KeyPicker' and Addon.SyncToggleState then
                        Addon.Toggled = Bool
                        Addon:Update()
                    end
                end

                Library:SafeCallback(Toggle.Callback, Toggle.Value);
                Library:SafeCallback(Toggle.Changed, Toggle.Value);
                Library:UpdateDependencyBoxes();
            end;

            ToggleRegion.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                    Toggle:SetValue(not Toggle.Value) -- Why was it not like this from the start?
                    Library.SliderDragging = false;
                    Library:AttemptSave();
                end;
            end);

            if Toggle.Risky then
                Library:RemoveFromRegistry(ToggleLabel)
                ToggleLabel.TextColor3 = Library.RiskColor
                Library:AddToRegistry(ToggleLabel, { TextColor3 = 'RiskColor' })
            end

            Toggle:Display();
            Groupbox:AddBlank(Info.BlankSize or 5 + 2);
            Groupbox:Resize();

            Toggle.TextLabel = ToggleLabel;
            Toggle.Container = Container;
            setmetatable(Toggle, BaseAddons);

            Toggles[Idx] = Toggle;

            Library:UpdateDependencyBoxes();

            return Toggle;
        end;

        function Funcs:AddSlider(Idx, Info)
            assert(Info.Default, 'AddSlider: Missing default value.');
            assert(Info.Text, 'AddSlider: Missing slider text.');
            assert(Info.Min, 'AddSlider: Missing minimum value.');
            assert(Info.Max, 'AddSlider: Missing maximum value.');
            assert(Info.Rounding, 'AddSlider: Missing rounding value.');

            local Slider = {
                Value = Info.Default;
                Min = Info.Min;
                Max = Info.Max;
                Rounding = Info.Rounding;
                MaxSize = 232;
                Type = 'Slider';
                Callback = Info.Callback or function(Value) end;
            };

            local Groupbox = self;
            local Container = Groupbox.Container;

            if not Info.Compact then
                Library:CreateLabel({
                    Size = UDim2.new(1, 0, 0, 10);
                    TextSize = 14;
                    Text = Info.Text;
                    TextXAlignment = Enum.TextXAlignment.Left;
                    TextYAlignment = Enum.TextYAlignment.Bottom;
                    ZIndex = 5;
                    Parent = Container;
                });

                Groupbox:AddBlank(3);
            end

            local SliderOuter = Library:Create('Frame', {
                BackgroundColor3 = Color3.new(0, 0, 0);
                BorderColor3 = Color3.new(0, 0, 0);
                Size = UDim2.new(1, -4, 0, 13);
                ZIndex = 5;
                Parent = Container;
            });

            Library:AddToRegistry(SliderOuter, {
                BorderColor3 = 'Black';
            });

            local SliderInner = Library:Create('Frame', {
                BackgroundColor3 = Library.MainColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 6;
                Parent = SliderOuter;
            });

            Library:AddToRegistry(SliderInner, {
                BackgroundColor3 = 'MainColor';
                BorderColor3 = 'OutlineColor';
            });

            local Fill = Library:Create('Frame', {
                BackgroundColor3 = Library.AccentColor;
                BorderColor3 = Library.AccentColorDark;
                Size = UDim2.new(0, 0, 1, 0);
                ZIndex = 7;
                Parent = SliderInner;
            });

            Library:AddToRegistry(Fill, {
                BackgroundColor3 = 'AccentColor';
                BorderColor3 = 'AccentColorDark';
            });

            local HideBorderRight = Library:Create('Frame', {
                BackgroundColor3 = Library.AccentColor;
                BorderSizePixel = 0;
                Position = UDim2.new(1, 0, 0, 0);
                Size = UDim2.new(0, 1, 1, 0);
                ZIndex = 8;
                Parent = Fill;
            });

            Library:AddToRegistry(HideBorderRight, {
                BackgroundColor3 = 'AccentColor';
            });

            local DisplayLabel = Library:CreateLabel({
                Size = UDim2.new(1, 0, 1, 0);
                TextSize = 14;
                Text = 'Infinite';
                ZIndex = 9;
                Parent = SliderInner;
            });

            Library:OnHighlight(SliderOuter, SliderOuter,
                { BorderColor3 = 'AccentColor' },
                { BorderColor3 = 'Black' }
            );

            if type(Info.Tooltip) == 'string' then
                Library:AddToolTip(Info.Tooltip, SliderOuter)
            end

            function Slider:UpdateColors()
                Fill.BackgroundColor3 = Library.AccentColor;
                Fill.BorderColor3 = Library.AccentColorDark;
            end;

            function Slider:Display()
                local Suffix = Info.Suffix or '';

                if Info.Compact then
                    DisplayLabel.Text = Info.Text .. ': ' .. Slider.Value .. Suffix
                elseif Info.HideMax then
                    DisplayLabel.Text = string.format('%s', Slider.Value .. Suffix)
                else
                    DisplayLabel.Text = string.format('%s/%s', Slider.Value .. Suffix, Slider.Max .. Suffix);
                end

                local X = math.ceil(Library:MapValue(Slider.Value, Slider.Min, Slider.Max, 0, Slider.MaxSize));
                Fill.Size = UDim2.new(0, X, 1, 0);

                HideBorderRight.Visible = not (X == Slider.MaxSize or X == 0);
            end;

            function Slider:OnChanged(Func)
                Slider.Changed = Func;
                Func(Slider.Value);
            end;

            local function Round(Value)
                if Slider.Rounding == 0 then
                    return math.floor(Value);
                end;


                return tonumber(string.format('%.' .. Slider.Rounding .. 'f', Value))
            end;

            function Slider:GetValueFromXOffset(X)
                return Round(Library:MapValue(X, 0, Slider.MaxSize, Slider.Min, Slider.Max));
            end;

            function Slider:SetValue(Str)
                local Num = tonumber(Str);

                if (not Num) then
                    return;
                end;

                Num = math.clamp(Num, Slider.Min, Slider.Max);

                Slider.Value = Num;
                Slider:Display();

                Library:SafeCallback(Slider.Callback, Slider.Value);
                Library:SafeCallback(Slider.Changed, Slider.Value);
            end;

            SliderInner.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                    Library.SliderDragging = true;
                    local mPos = Mouse.X;
                    local gPos = Fill.Size.X.Offset;
                    local Diff = mPos - (Fill.AbsolutePosition.X + gPos);

                    while InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                        local nMPos = Mouse.X;
                        local nX = math.clamp(gPos + (nMPos - mPos) + Diff, 0, Slider.MaxSize);

                        local nValue = Slider:GetValueFromXOffset(nX);
                        local OldValue = Slider.Value;
                        Slider.Value = nValue;

                        Slider:Display();

                        if nValue ~= OldValue then
                            Library:SafeCallback(Slider.Callback, Slider.Value);
                            Library:SafeCallback(Slider.Changed, Slider.Value);
                        end;

                        RenderStepped:Wait();
                    end;

                    Library.SliderDragging = false;
                    Library:AttemptSave();
                end;
            end);

            Slider:Display();
            Groupbox:AddBlank(Info.BlankSize or 6);
            Groupbox:Resize();

            Options[Idx] = Slider;

            return Slider;
        end;

        function Funcs:AddDropdown(Idx, Info)
            if Info.SpecialType == 'Player' then
                Info.Values = GetPlayersString();
                Info.AllowNull = true;
            elseif Info.SpecialType == 'Team' then
                Info.Values = GetTeamsString();
                Info.AllowNull = true;
            end;

            assert(Info.Values, 'AddDropdown: Missing dropdown value list.');
            assert(Info.AllowNull or Info.Default, 'AddDropdown: Missing default value. Pass `AllowNull` as true if this was intentional.')

            if (not Info.Text) then
                Info.Compact = true;
            end;

            local Dropdown = {
                Values = Info.Values;
                Value = Info.Multi and {};
                Multi = Info.Multi;
                Type = 'Dropdown';
                SpecialType = Info.SpecialType; -- can be either 'Player' or 'Team'
                Callback = Info.Callback or function(Value) end;
            };

            local Groupbox = self;
            local Container = Groupbox.Container;

            local RelativeOffset = 0;

            if not Info.Compact then
                local DropdownLabel = Library:CreateLabel({
                    Size = UDim2.new(1, 0, 0, 10);
                    TextSize = 14;
                    Text = Info.Text;
                    TextXAlignment = Enum.TextXAlignment.Left;
                    TextYAlignment = Enum.TextYAlignment.Bottom;
                    ZIndex = 5;
                    Parent = Container;
                });

                Groupbox:AddBlank(3);
            end

            for _, Element in next, Container:GetChildren() do
                if not Element:IsA('UIListLayout') then
                    RelativeOffset = RelativeOffset + Element.Size.Y.Offset;
                end;
            end;

            local DropdownOuter = Library:Create('Frame', {
                BackgroundColor3 = Color3.new(0, 0, 0);
                BorderColor3 = Color3.new(0, 0, 0);
                Size = UDim2.new(1, -4, 0, 20);
                Active = true;
                ZIndex = 5;
                Parent = Container;
            });

            Library:AddToRegistry(DropdownOuter, {
                BorderColor3 = 'Black';
            });

            local DropdownInner = Library:Create('Frame', {
                BackgroundColor3 = Library.MainColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 6;
                Parent = DropdownOuter;
            });

            Library:AddToRegistry(DropdownInner, {
                BackgroundColor3 = 'MainColor';
                BorderColor3 = 'OutlineColor';
            });

            Library:Create('UIGradient', {
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
                    ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212))
                });
                Rotation = 90;
                Parent = DropdownInner;
            });

            local DropdownArrow = Library:Create('ImageLabel', {
                AnchorPoint = Vector2.new(0, 0.5);
                BackgroundTransparency = 1;
                Position = UDim2.new(1, -16, 0.5, 0);
                Size = UDim2.new(0, 12, 0, 12);
                Image = 'http://www.roblox.com/asset/?id=6282522798';
                ZIndex = 8;
                Parent = DropdownInner;
            });

            local ItemList = Library:CreateLabel({
                Position = UDim2.new(0, 5, 0, 0);
                Size = UDim2.new(1, -5, 1, 0);
                TextSize = 14;
                Text = '--';
                TextXAlignment = Enum.TextXAlignment.Left;
                TextWrapped = true;
                ZIndex = 7;
                Parent = DropdownInner;
            });

            Library:OnHighlight(DropdownOuter, DropdownOuter,
                { BorderColor3 = 'AccentColor' },
                { BorderColor3 = 'Black' }
            );

            if type(Info.Tooltip) == 'string' then
                Library:AddToolTip(Info.Tooltip, DropdownOuter)
            end

            local MAX_DROPDOWN_ITEMS = 8;

            local ListOuter = Library:Create('Frame', {
                AnchorPoint = Vector2.new(0, 0);
                BackgroundColor3 = Color3.new(0, 0, 0);
                BorderColor3 = Color3.new(0, 0, 0);
                ClipsDescendants = true;
                ZIndex = 20;
                Visible = false;
                Parent = ScreenGui;
            });

            local function RecalculateListPosition()
                local h = (DropdownOuter.AbsoluteSize.Y > 0) and DropdownOuter.AbsoluteSize.Y or DropdownOuter.Size.Y.Offset;
                local sgPos = ScreenGui.AbsolutePosition;
                local x = DropdownOuter.AbsolutePosition.X - sgPos.X;
                local y = DropdownOuter.AbsolutePosition.Y - sgPos.Y + h + 1;
                ListOuter.Position = UDim2.fromOffset(x, y);
            end;

            local function RecalculateListSize(YSize)
                local w = (DropdownOuter.AbsoluteSize.X > 0) and DropdownOuter.AbsoluteSize.X or 180;
                ListOuter.Size = UDim2.fromOffset(w, YSize or (MAX_DROPDOWN_ITEMS * 20 + 2));
            end;

            RecalculateListPosition();
            RecalculateListSize();

            DropdownOuter:GetPropertyChangedSignal('AbsolutePosition'):Connect(RecalculateListPosition);

            local ListInner = Library:Create('Frame', {
                BackgroundColor3 = Library.MainColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                BorderSizePixel = 0;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 21;
                Parent = ListOuter;
            });

            Library:AddToRegistry(ListInner, {
                BackgroundColor3 = 'MainColor';
                BorderColor3 = 'OutlineColor';
            });

            local Scrolling = Library:Create('ScrollingFrame', {
                BackgroundTransparency = 1;
                BorderSizePixel = 0;
                CanvasSize = UDim2.new(0, 0, 0, 0);
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 21;
                Parent = ListInner;

                TopImage = 'rbxasset://textures/ui/Scroll/scroll-middle.png',
                BottomImage = 'rbxasset://textures/ui/Scroll/scroll-middle.png',

                ScrollBarThickness = 3,
                ScrollBarImageColor3 = Library.AccentColor,
            });

            Library:AddToRegistry(Scrolling, {
                ScrollBarImageColor3 = 'AccentColor'
            })

            Library:Create('UIListLayout', {
                Padding = UDim.new(0, 0);
                FillDirection = Enum.FillDirection.Vertical;
                SortOrder = Enum.SortOrder.LayoutOrder;
                Parent = Scrolling;
            });

            function Dropdown:Display()
                local Values = Dropdown.Values;
                local Str = '';

                if Info.Multi then
                    for Idx, Value in next, Values do
                        if Dropdown.Value[Value] then
                            Str = Str .. Value .. ', ';
                        end;
                    end;

                    Str = Str:sub(1, #Str - 2);
                else
                    Str = Dropdown.Value or '';
                end;

                ItemList.Text = (Str == '' and '--' or Str);
            end;

            function Dropdown:GetActiveValues()
                if Info.Multi then
                    local T = {};

                    for Value, Bool in next, Dropdown.Value do
                        table.insert(T, Value);
                    end;

                    return T;
                else
                    return Dropdown.Value and 1 or 0;
                end;
            end;

            function Dropdown:BuildDropdownList()
                local Values = Dropdown.Values;
                local Buttons = {};

                for _, Element in next, Scrolling:GetChildren() do
                    if not Element:IsA('UIListLayout') then
                        Element:Destroy();
                    end;
                end;

                local Count = 0;

                for Idx, Value in next, Values do
                    local Table = {};

                    Count = Count + 1;

                    local Button = Library:Create('Frame', {
                        BackgroundColor3 = Library.MainColor;
                        BorderColor3 = Library.OutlineColor;
                        BorderMode = Enum.BorderMode.Middle;
                        Size = UDim2.new(1, -1, 0, 20);
                        ZIndex = 23;
                        Active = true,
                        Parent = Scrolling;
                    });

                    Library:AddToRegistry(Button, {
                        BackgroundColor3 = 'MainColor';
                        BorderColor3 = 'OutlineColor';
                    });

                    local ButtonLabel = Library:CreateLabel({
                        Active = false;
                        Size = UDim2.new(1, -6, 1, 0);
                        Position = UDim2.new(0, 6, 0, 0);
                        TextSize = 14;
                        Text = Value;
                        TextXAlignment = Enum.TextXAlignment.Left;
                        ZIndex = 25;
                        Parent = Button;
                    });

                    Library:OnHighlight(Button, Button,
                        { BorderColor3 = 'AccentColor', ZIndex = 24 },
                        { BorderColor3 = 'OutlineColor', ZIndex = 23 }
                    );

                    local Selected;

                    if Info.Multi then
                        Selected = Dropdown.Value[Value];
                    else
                        Selected = Dropdown.Value == Value;
                    end;

                    function Table:UpdateButton()
                        if Info.Multi then
                            Selected = Dropdown.Value[Value];
                        else
                            Selected = Dropdown.Value == Value;
                        end;

                        ButtonLabel.TextColor3 = Selected and Library.AccentColor or Library.FontColor;
                        Library.RegistryMap[ButtonLabel].Properties.TextColor3 = Selected and 'AccentColor' or 'FontColor';
                    end;

                    ButtonLabel.InputBegan:Connect(function(Input)
                        if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                            local Try = not Selected;

                            if Dropdown:GetActiveValues() == 1 and (not Try) and (not Info.AllowNull) then
                            else
                                if Info.Multi then
                                    Selected = Try;

                                    if Selected then
                                        Dropdown.Value[Value] = true;
                                    else
                                        Dropdown.Value[Value] = nil;
                                    end;
                                else
                                    Selected = Try;

                                    if Selected then
                                        Dropdown.Value = Value;
                                    else
                                        Dropdown.Value = nil;
                                    end;

                                    for _, OtherButton in next, Buttons do
                                        OtherButton:UpdateButton();
                                    end;
                                end;

                                Table:UpdateButton();
                                Dropdown:Display();

                                Library:SafeCallback(Dropdown.Callback, Dropdown.Value);
                                Library:SafeCallback(Dropdown.Changed, Dropdown.Value);

                                Library:AttemptSave();
                            end;
                        end;
                    end);

                    Table:UpdateButton();
                    Dropdown:Display();

                    Buttons[Button] = Table;
                end;

                Scrolling.CanvasSize = UDim2.fromOffset(0, (Count * 20) + 1);

                local Y = math.clamp(Count * 20, 0, MAX_DROPDOWN_ITEMS * 20) + 1;
                RecalculateListSize(Y);
            end;

            function Dropdown:SetValues(NewValues)
                if NewValues then
                    Dropdown.Values = NewValues;
                end;

                Dropdown:BuildDropdownList();
            end;

            local lastOpenTime = 0;

            function Dropdown:OpenDropdown()
                lastOpenTime = tick();
                RecalculateListPosition();
                local w = (DropdownOuter.AbsoluteSize.X > 0) and DropdownOuter.AbsoluteSize.X or 180;
                local targetY = math.clamp(#Dropdown.Values * 20, 20, MAX_DROPDOWN_ITEMS * 20) + 1;
                ListOuter.Size = UDim2.fromOffset(w, 0);
                ListOuter.Visible = true;
                Library.OpenedFrames[ListOuter] = true;
                DropdownArrow.Rotation = 180;
                TweenService:Create(ListOuter, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                    Size = UDim2.fromOffset(w, targetY);
                }):Play();
            end;

            function Dropdown:CloseDropdown()
                ListOuter.Visible = false;
                Library.OpenedFrames[ListOuter] = nil;
                DropdownArrow.Rotation = 0;
            end;

            function Dropdown:OnChanged(Func)
                Dropdown.Changed = Func;
                Func(Dropdown.Value);
            end;

            function Dropdown:SetValue(Val)
                if Dropdown.Multi then
                    local nTable = {};

                    for Value, Bool in next, Val do
                        if table.find(Dropdown.Values, Value) then
                            nTable[Value] = true
                        end;
                    end;

                    Dropdown.Value = nTable;
                else
                    if (not Val) then
                        Dropdown.Value = nil;
                    elseif table.find(Dropdown.Values, Val) then
                        Dropdown.Value = Val;
                    end;
                end;

                Dropdown:BuildDropdownList();

                Library:SafeCallback(Dropdown.Callback, Dropdown.Value);
                Library:SafeCallback(Dropdown.Changed, Dropdown.Value);
            end;

            local DropdownClickBtn = Library:Create('TextButton', {
                BackgroundTransparency = 1;
                BorderSizePixel = 0;
                Size = UDim2.new(1, 0, 1, 0);
                Text = '';
                AutoButtonColor = false;
                ZIndex = 9;
                Parent = DropdownOuter;
            });

            DropdownClickBtn.MouseButton1Click:Connect(function()
                if Library:MouseIsOverOpenedFrame() then
                    return;
                end;
                if ListOuter.Visible then
                    Dropdown:CloseDropdown();
                else
                    Dropdown:OpenDropdown();
                end;
            end);

            InputService.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 and ListOuter.Visible then
                    if (tick() - lastOpenTime) < 0.08 or Library:IsMouseOverFrame(DropdownOuter) then
                        return;
                    end;
                    local AbsPos, AbsSize = ListOuter.AbsolutePosition, ListOuter.AbsoluteSize;
                    local ml = InputService:GetMouseLocation();
                    local mx = ScreenGui.IgnoreGuiInset and ml.X or Mouse.X;
                    local my = ScreenGui.IgnoreGuiInset and ml.Y or Mouse.Y;

                    if mx < AbsPos.X or mx > AbsPos.X + AbsSize.X
                        or my < AbsPos.Y or my > AbsPos.Y + AbsSize.Y then

                        Dropdown:CloseDropdown();
                    end;
                end;
            end);

            Dropdown:BuildDropdownList();
            Dropdown:Display();

            local Defaults = {}

            if type(Info.Default) == 'string' then
                local Idx = table.find(Dropdown.Values, Info.Default)
                if Idx then
                    table.insert(Defaults, Idx)
                end
            elseif type(Info.Default) == 'table' then
                for _, Value in next, Info.Default do
                    local Idx = table.find(Dropdown.Values, Value)
                    if Idx then
                        table.insert(Defaults, Idx)
                    end
                end
            elseif type(Info.Default) == 'number' and Dropdown.Values[Info.Default] ~= nil then
                table.insert(Defaults, Info.Default)
            end

            if next(Defaults) then
                for i = 1, #Defaults do
                    local Index = Defaults[i]
                    if Info.Multi then
                        Dropdown.Value[Dropdown.Values[Index]] = true
                    else
                        Dropdown.Value = Dropdown.Values[Index];
                    end

                    if (not Info.Multi) then break end
                end

                Dropdown:BuildDropdownList();
                Dropdown:Display();
            end

            Groupbox:AddBlank(Info.BlankSize or 5);
            Groupbox:Resize();

            Options[Idx] = Dropdown;

            return Dropdown;
        end;

        function Funcs:AddDependencyBox()
            local Depbox = {
                Dependencies = {};
            };
            
            local Groupbox = self;
            local Container = Groupbox.Container;

            local Holder = Library:Create('Frame', {
                BackgroundTransparency = 1;
                Size = UDim2.new(1, 0, 0, 0);
                Visible = false;
                Parent = Container;
            });

            local Frame = Library:Create('Frame', {
                BackgroundTransparency = 1;
                Size = UDim2.new(1, 0, 1, 0);
                Visible = true;
                Parent = Holder;
            });

            local Layout = Library:Create('UIListLayout', {
                FillDirection = Enum.FillDirection.Vertical;
                SortOrder = Enum.SortOrder.LayoutOrder;
                Parent = Frame;
            });

            function Depbox:Resize()
                Holder.Size = UDim2.new(1, 0, 0, Layout.AbsoluteContentSize.Y);
                Groupbox:Resize();
            end;

            Layout:GetPropertyChangedSignal('AbsoluteContentSize'):Connect(function()
                Depbox:Resize();
            end);

            Holder:GetPropertyChangedSignal('Visible'):Connect(function()
                Depbox:Resize();
            end);

            function Depbox:Update()
                for _, Dependency in next, Depbox.Dependencies do
                    local Elem = Dependency[1];
                    local Value = Dependency[2];

                    if Elem.Type == 'Toggle' and Elem.Value ~= Value then
                        Holder.Visible = false;
                        Depbox:Resize();
                        return;
                    end;
                end;

                Holder.Visible = true;
                Depbox:Resize();
            end;

            function Depbox:SetupDependencies(Dependencies)
                for _, Dependency in next, Dependencies do
                    assert(type(Dependency) == 'table', 'SetupDependencies: Dependency is not of type `table`.');
                    assert(Dependency[1], 'SetupDependencies: Dependency is missing element argument.');
                    assert(Dependency[2] ~= nil, 'SetupDependencies: Dependency is missing value argument.');
                end;

                Depbox.Dependencies = Dependencies;
                Depbox:Update();
            end;

            Depbox.Container = Frame;

            setmetatable(Depbox, BaseGroupbox);

            table.insert(Library.DependencyBoxes, Depbox);

            return Depbox;
        end;

        BaseGroupbox.__index = Funcs;
        BaseGroupbox.__namecall = function(Table, Key, ...)
            return Funcs[Key](...);
        end;
    end;

    -- < Create other UI elements >
    do
        Library.NotificationArea = Library:Create('Frame', {
            BackgroundTransparency = 1;
            Position = UDim2.new(0, 0, 0, 40);
            Size = UDim2.new(0, 300, 0, 200);
            ZIndex = 100;
            Parent = ScreenGui;
        });

        Library:Create('UIListLayout', {
            Padding = UDim.new(0, 4);
            FillDirection = Enum.FillDirection.Vertical;
            SortOrder = Enum.SortOrder.LayoutOrder;
            Parent = Library.NotificationArea;
        });

        local WatermarkOuter = Library:Create('Frame', {
            BorderColor3 = Color3.new(0, 0, 0);
            Position = UDim2.new(0, 20, 0, 50);
            Size = UDim2.new(0, 213, 0, 20);
            ZIndex = 200;
            Visible = false;
            Parent = ScreenGui;
        });

        local WatermarkInner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.AccentColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 201;
            Parent = WatermarkOuter;
        });

        Library:AddToRegistry(WatermarkInner, {
            BorderColor3 = 'AccentColor';
        });

        local InnerFrame = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(1, 1, 1);
            BorderSizePixel = 0;
            Position = UDim2.new(0, 1, 0, 1);
            Size = UDim2.new(1, -2, 1, -2);
            ZIndex = 202;
            Parent = WatermarkInner;
        });

        local Gradient = Library:Create('UIGradient', {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Library:GetDarkerColor(Library.MainColor)),
                ColorSequenceKeypoint.new(1, Library.MainColor),
            });
            Rotation = -90;
            Parent = InnerFrame;
        });

        Library:AddToRegistry(Gradient, {
            Color = function()
                return ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Library:GetDarkerColor(Library.MainColor)),
                    ColorSequenceKeypoint.new(1, Library.MainColor),
                });
            end
        });

        local WatermarkLabel = Library:CreateLabel({
            Position = UDim2.new(0, 5, 0, 0);
            Size = UDim2.new(1, -4, 1, 0);
            TextSize = 14;
            TextXAlignment = Enum.TextXAlignment.Left;
            ZIndex = 203;
            Parent = InnerFrame;
        });

        Library.Watermark = WatermarkOuter;
        Library.WatermarkText = WatermarkLabel;
        Library:MakeDraggable(Library.Watermark);



        local KeybindOuter = Library:Create('Frame', {
            AnchorPoint = Vector2.new(0, 0.5);
            BorderColor3 = Color3.new(0, 0, 0);
            Position = UDim2.new(0, 10, 0.5, 0);
            Size = UDim2.new(0, 210, 0, 20);
            Visible = false;
            ZIndex = 100;
            Parent = ScreenGui;
        });

        local KeybindInner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 101;
            Parent = KeybindOuter;
        });

        Library:AddToRegistry(KeybindInner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        }, true);

        local ColorFrame = Library:Create('Frame', {
            BackgroundColor3 = Library.AccentColor;
            BorderSizePixel = 0;
            Size = UDim2.new(1, 0, 0, 2);
            ZIndex = 102;
            Parent = KeybindInner;
        });

        Library:AddToRegistry(ColorFrame, {
            BackgroundColor3 = 'AccentColor';
        }, true);

        local KeybindLabel = Library:CreateLabel({
            Size = UDim2.new(1, 0, 0, 20);
            Position = UDim2.fromOffset(5, 2),
            TextXAlignment = Enum.TextXAlignment.Left,

            Text = 'Keybinds';
            ZIndex = 104;
            Parent = KeybindInner;
        });

        local KeybindContainer = Library:Create('Frame', {
            BackgroundTransparency = 1;
            Size = UDim2.new(1, 0, 1, -20);
            Position = UDim2.new(0, 0, 0, 20);
            ZIndex = 1;
            Parent = KeybindInner;
        });

        Library:Create('UIListLayout', {
            FillDirection = Enum.FillDirection.Vertical;
            SortOrder = Enum.SortOrder.LayoutOrder;
            Parent = KeybindContainer;
        });

        Library:Create('UIPadding', {
            PaddingLeft = UDim.new(0, 5),
            Parent = KeybindContainer,
        })

        Library.KeybindFrame = KeybindOuter;
        Library.KeybindContainer = KeybindContainer;
        Library:MakeDraggable(KeybindOuter);
    end;

    function Library:SetWatermarkVisibility(Bool)
        Library.Watermark.Visible = Bool;
    end;

    function Library:SetWatermark(Text)
        local X, Y = Library:GetTextBounds(Text, Library.Font, 14);
        Library.Watermark.Size = UDim2.new(0, X + 15, 0, (Y * 1.5) + 3);
        Library:SetWatermarkVisibility(true)

        Library.WatermarkText.Text = Text;
    end;

    function Library:Notify(Text, Time)
        local XSize, YSize = Library:GetTextBounds(Text, Library.Font, 14);

        YSize = YSize + 7

        local NotifyOuter = Library:Create('Frame', {
            BorderColor3 = Color3.new(0, 0, 0);
            Position = UDim2.new(0, 100, 0, 10);
            Size = UDim2.new(0, 0, 0, YSize);
            ClipsDescendants = true;
            ZIndex = 100;
            Parent = Library.NotificationArea;
        });

        local NotifyInner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 101;
            Parent = NotifyOuter;
        });

        Library:AddToRegistry(NotifyInner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        }, true);

        local InnerFrame = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(1, 1, 1);
            BorderSizePixel = 0;
            Position = UDim2.new(0, 1, 0, 1);
            Size = UDim2.new(1, -2, 1, -2);
            ZIndex = 102;
            Parent = NotifyInner;
        });

        local Gradient = Library:Create('UIGradient', {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Library:GetDarkerColor(Library.MainColor)),
                ColorSequenceKeypoint.new(1, Library.MainColor),
            });
            Rotation = -90;
            Parent = InnerFrame;
        });

        Library:AddToRegistry(Gradient, {
            Color = function()
                return ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Library:GetDarkerColor(Library.MainColor)),
                    ColorSequenceKeypoint.new(1, Library.MainColor),
                });
            end
        });

        local NotifyLabel = Library:CreateLabel({
            Position = UDim2.new(0, 4, 0, 0);
            Size = UDim2.new(1, -4, 1, 0);
            Text = Text;
            TextXAlignment = Enum.TextXAlignment.Left;
            TextSize = 14;
            ZIndex = 103;
            Parent = InnerFrame;
        });

        local LeftColor = Library:Create('Frame', {
            BackgroundColor3 = Library.AccentColor;
            BorderSizePixel = 0;
            Position = UDim2.new(0, -1, 0, -1);
            Size = UDim2.new(0, 3, 1, 2);
            ZIndex = 104;
            Parent = NotifyOuter;
        });

        Library:AddToRegistry(LeftColor, {
            BackgroundColor3 = 'AccentColor';
        }, true);

        pcall(NotifyOuter.TweenSize, NotifyOuter, UDim2.new(0, XSize + 8 + 4, 0, YSize), 'Out', 'Quad', 0.4, true);

        task.spawn(function()
            wait(Time or 5);

            pcall(NotifyOuter.TweenSize, NotifyOuter, UDim2.new(0, 0, 0, YSize), 'Out', 'Quad', 0.4, true);

            wait(0.4);

            NotifyOuter:Destroy();
        end);
    end;

    function Library:CreateWindow(...)
        local Arguments = { ... }
        local Config = { AnchorPoint = Vector2.zero }

        if type(...) == 'table' then
            Config = ...;
        else
            Config.Title = Arguments[1]
            Config.AutoShow = Arguments[2] or false;
        end

        if type(Config.Title) ~= 'string' then Config.Title = 'No title' end
        if type(Config.TabPadding) ~= 'number' then Config.TabPadding = 0 end
        if type(Config.MenuFadeTime) ~= 'number' then Config.MenuFadeTime = 0.2 end

        if typeof(Config.Position) ~= 'UDim2' then Config.Position = UDim2.fromOffset(175, 50) end
        if typeof(Config.Size) ~= 'UDim2' then Config.Size = UDim2.fromOffset(550, 600) end

        if Config.Center then
            Config.AnchorPoint = Vector2.new(0.5, 0.5)
            Config.Position = UDim2.fromScale(0.5, 0.5)
        end

        local Window = {
            Tabs = {};
        };

        local Outer = Library:Create('Frame', {
            AnchorPoint = Config.AnchorPoint,
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderSizePixel = 0;
            Position = Config.Position,
            Size = Config.Size,
            Visible = false;
            ZIndex = 1;
            Parent = ScreenGui;
        });
        Library.MainOuter = Outer;

        Library:MakeDraggable(Outer, 600);

        local Inner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.AccentColor;
            BorderMode = Enum.BorderMode.Inset;
            Position = UDim2.new(0, 1, 0, 1);
            Size = UDim2.new(1, -2, 1, -2);
            ZIndex = 1;
            Parent = Outer;
        });

        Library:AddToRegistry(Inner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'AccentColor';
        });

        local ScriptTitleLabel = Library:CreateLabel({
            Position = UDim2.new(0, 10, 0, 0);
            Size = UDim2.new(0, 150, 0, 25);
            Text = 'Melancholy';
            TextXAlignment = Enum.TextXAlignment.Left;
            ZIndex = 1;
            Parent = Inner;
        });

        local WindowLabel = Library:CreateLabel({
            AnchorPoint = Vector2.new(0.5, 0);
            Position = UDim2.new(0.5, 0, 0, 0);
            Size = UDim2.new(0, 300, 0, 25);
            Text = Config.Title or 'Street Life Remastered';
            TextXAlignment = Enum.TextXAlignment.Center;
            ZIndex = 1;
            Parent = Inner;
        });

        local AuthorLabel = Library:CreateLabel({
            AnchorPoint = Vector2.new(1, 0);
            Position = UDim2.new(1, -10, 0, 0);
            Size = UDim2.new(0, 130, 0, 25);
            Text = 'Made by AceX530';
            Visible = true;
            TextXAlignment = Enum.TextXAlignment.Right;
            ZIndex = 1;
            Parent = Inner;
        });

        local MainSectionOuter = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Library.OutlineColor;
            Position = UDim2.new(0, 8, 0, 25);
            Size = UDim2.new(1, -16, 1, -33);
            ZIndex = 1;
            Parent = Inner;
        });

        Library:AddToRegistry(MainSectionOuter, {
            BackgroundColor3 = 'BackgroundColor';
            BorderColor3 = 'OutlineColor';
        });

        local MainSectionInner = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Color3.new(0, 0, 0);
            BorderMode = Enum.BorderMode.Inset;
            Position = UDim2.new(0, 0, 0, 0);
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 1;
            Parent = MainSectionOuter;
        });

        Library:AddToRegistry(MainSectionInner, {
            BackgroundColor3 = 'BackgroundColor';
        });

        local TabArea = Library:Create('Frame', {
            BackgroundTransparency = 1;
            Position = UDim2.new(0, 8, 0, 8);
            Size = UDim2.new(1, -16, 0, 21);
            ZIndex = 1;
            Parent = MainSectionInner;
        });

        local TabListLayout = Library:Create('UIListLayout', {
            Padding = UDim.new(0, Config.TabPadding);
            FillDirection = Enum.FillDirection.Horizontal;
            SortOrder = Enum.SortOrder.LayoutOrder;
            Parent = TabArea;
        });

        local TabContainer = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            Position = UDim2.new(0, 8, 0, 30);
            Size = UDim2.new(1, -16, 1, -38);
            ZIndex = 2;
            Parent = MainSectionInner;
        });
        

        Library:AddToRegistry(TabContainer, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        });

        function Window:SetWindowTitle(Title)
            WindowLabel.Text = Title;
        end;

        function Window:AddTab(Name)
            local Tab = {
                Groupboxes = {};
                Tabboxes = {};
            };

            local TabButtonWidth = Library:GetTextBounds(Name, Library.Font, 16);

            local TabButton = Library:Create('Frame', {
                BackgroundColor3 = Library.BackgroundColor;
                BorderColor3 = Library.OutlineColor;
                Size = UDim2.new(0, TabButtonWidth + 8 + 4, 1, 0);
                ZIndex = 1;
                Parent = TabArea;
            });

            Library:AddToRegistry(TabButton, {
                BackgroundColor3 = 'BackgroundColor';
                BorderColor3 = 'OutlineColor';
            });

            local TabButtonLabel = Library:CreateLabel({
                Position = UDim2.new(0, 0, 0, 0);
                Size = UDim2.new(1, 0, 1, -1);
                Text = Name;
                ZIndex = 1;
                Parent = TabButton;
            });

            local Blocker = Library:Create('Frame', {
                BackgroundColor3 = Library.MainColor;
                BorderSizePixel = 0;
                Position = UDim2.new(0, 0, 1, 0);
                Size = UDim2.new(1, 0, 0, 1);
                BackgroundTransparency = 1;
                ZIndex = 3;
                Parent = TabButton;
            });

            Library:AddToRegistry(Blocker, {
                BackgroundColor3 = 'MainColor';
            });

            local TabFrame = Library:Create('Frame', {
                Name = 'TabFrame',
                BackgroundTransparency = 1;
                Position = UDim2.new(0, 0, 0, 0);
                Size = UDim2.new(1, 0, 1, 0);
                Visible = false;
                ZIndex = 2;
                Parent = TabContainer;
            });

            local LeftSide = Library:Create('ScrollingFrame', {
                BackgroundTransparency = 1;
                BorderSizePixel = 0;
                Position = UDim2.new(0, 8 - 1, 0, 8 - 1);
                Size = UDim2.new(0.5, -12 + 2, 0, 507 + 2);
                CanvasSize = UDim2.new(0, 0, 0, 0);
                BottomImage = '';
                TopImage = '';
                ScrollBarThickness = 0;
                ZIndex = 2;
                Parent = TabFrame;
            });

            local RightSide = Library:Create('ScrollingFrame', {
                BackgroundTransparency = 1;
                BorderSizePixel = 0;
                Position = UDim2.new(0.5, 4 + 1, 0, 8 - 1);
                Size = UDim2.new(0.5, -12 + 2, 0, 507 + 2);
                CanvasSize = UDim2.new(0, 0, 0, 0);
                BottomImage = '';
                TopImage = '';
                ScrollBarThickness = 0;
                ZIndex = 2;
                Parent = TabFrame;
            });

            Library:Create('UIListLayout', {
                Padding = UDim.new(0, 8);
                FillDirection = Enum.FillDirection.Vertical;
                SortOrder = Enum.SortOrder.LayoutOrder;
                HorizontalAlignment = Enum.HorizontalAlignment.Center;
                Parent = LeftSide;
            });

            Library:Create('UIListLayout', {
                Padding = UDim.new(0, 8);
                FillDirection = Enum.FillDirection.Vertical;
                SortOrder = Enum.SortOrder.LayoutOrder;
                HorizontalAlignment = Enum.HorizontalAlignment.Center;
                Parent = RightSide;
            });

            for _, Side in next, { LeftSide, RightSide } do
                Side:WaitForChild('UIListLayout'):GetPropertyChangedSignal('AbsoluteContentSize'):Connect(function()
                    Side.CanvasSize = UDim2.fromOffset(0, Side.UIListLayout.AbsoluteContentSize.Y);
                end);
            end;

            function Tab:ShowTab()
                for _, Tab in next, Window.Tabs do
                    Tab:HideTab();
                end;

                Blocker.BackgroundTransparency = 0;
                TabButton.BackgroundColor3 = Library.MainColor;
                Library.RegistryMap[TabButton].Properties.BackgroundColor3 = 'MainColor';
                TabFrame.Visible = true;
            end;

            function Tab:HideTab()
                Blocker.BackgroundTransparency = 1;
                TabButton.BackgroundColor3 = Library.BackgroundColor;
                Library.RegistryMap[TabButton].Properties.BackgroundColor3 = 'BackgroundColor';
                TabFrame.Visible = false;
            end;

            function Tab:SetLayoutOrder(Position)
                TabButton.LayoutOrder = Position;
                TabListLayout:ApplyLayout();
            end;

            function Tab:AddGroupbox(Info)
                local Groupbox = {};

                local BoxOuter = Library:Create('Frame', {
                    BackgroundColor3 = Library.BackgroundColor;
                    BorderColor3 = Library.OutlineColor;
                    BorderMode = Enum.BorderMode.Inset;
                    Size = UDim2.new(1, 0, 0, 507 + 2);
                    ZIndex = 2;
                    Parent = Info.Side == 1 and LeftSide or RightSide;
                });

                Library:AddToRegistry(BoxOuter, {
                    BackgroundColor3 = 'BackgroundColor';
                    BorderColor3 = 'OutlineColor';
                });

                local BoxInner = Library:Create('Frame', {
                    BackgroundColor3 = Library.BackgroundColor;
                    BorderColor3 = Color3.new(0, 0, 0);
                    -- BorderMode = Enum.BorderMode.Inset;
                    Size = UDim2.new(1, -2, 1, -2);
                    Position = UDim2.new(0, 1, 0, 1);
                    ZIndex = 4;
                    Parent = BoxOuter;
                });

                Library:AddToRegistry(BoxInner, {
                    BackgroundColor3 = 'BackgroundColor';
                });

                local Highlight = Library:Create('Frame', {
                    BackgroundColor3 = Library.AccentColor;
                    BorderSizePixel = 0;
                    Size = UDim2.new(1, 0, 0, 2);
                    ZIndex = 5;
                    Parent = BoxInner;
                });

                Library:AddToRegistry(Highlight, {
                    BackgroundColor3 = 'AccentColor';
                });

                local GroupboxLabel = Library:CreateLabel({
                    Size = UDim2.new(1, 0, 0, 18);
                    Position = UDim2.new(0, 4, 0, 2);
                    TextSize = 14;
                    Text = Info.Name;
                    TextXAlignment = Enum.TextXAlignment.Left;
                    ZIndex = 5;
                    Parent = BoxInner;
                });

                local Container = Library:Create('Frame', {
                    BackgroundTransparency = 1;
                    Position = UDim2.new(0, 4, 0, 20);
                    Size = UDim2.new(1, -4, 1, -20);
                    ZIndex = 1;
                    Parent = BoxInner;
                });

                Library:Create('UIListLayout', {
                    FillDirection = Enum.FillDirection.Vertical;
                    SortOrder = Enum.SortOrder.LayoutOrder;
                    Parent = Container;
                });

                function Groupbox:Resize()
                    local Size = 0;

                    for _, Element in next, Groupbox.Container:GetChildren() do
                        if (not Element:IsA('UIListLayout')) and Element.Visible then
                            Size = Size + Element.Size.Y.Offset;
                        end;
                    end;

                    BoxOuter.Size = UDim2.new(1, 0, 0, 20 + Size + 2 + 2);
                end;

                Groupbox.Container = Container;
                setmetatable(Groupbox, BaseGroupbox);

                Groupbox:AddBlank(3);
                Groupbox:Resize();

                Tab.Groupboxes[Info.Name] = Groupbox;

                return Groupbox;
            end;

            function Tab:AddLeftGroupbox(Name)
                return Tab:AddGroupbox({ Side = 1; Name = Name; });
            end;

            function Tab:AddRightGroupbox(Name)
                return Tab:AddGroupbox({ Side = 2; Name = Name; });
            end;

            function Tab:AddTabbox(Info)
                local Tabbox = {
                    Tabs = {};
                };

                local BoxOuter = Library:Create('Frame', {
                    BackgroundColor3 = Library.BackgroundColor;
                    BorderColor3 = Library.OutlineColor;
                    BorderMode = Enum.BorderMode.Inset;
                    Size = UDim2.new(1, 0, 0, 0);
                    ZIndex = 2;
                    Parent = Info.Side == 1 and LeftSide or RightSide;
                });

                Library:AddToRegistry(BoxOuter, {
                    BackgroundColor3 = 'BackgroundColor';
                    BorderColor3 = 'OutlineColor';
                });

                local BoxInner = Library:Create('Frame', {
                    BackgroundColor3 = Library.BackgroundColor;
                    BorderColor3 = Color3.new(0, 0, 0);
                    -- BorderMode = Enum.BorderMode.Inset;
                    Size = UDim2.new(1, -2, 1, -2);
                    Position = UDim2.new(0, 1, 0, 1);
                    ZIndex = 4;
                    Parent = BoxOuter;
                });

                Library:AddToRegistry(BoxInner, {
                    BackgroundColor3 = 'BackgroundColor';
                });

                local Highlight = Library:Create('Frame', {
                    BackgroundColor3 = Library.AccentColor;
                    BorderSizePixel = 0;
                    Size = UDim2.new(1, 0, 0, 2);
                    ZIndex = 10;
                    Parent = BoxInner;
                });

                Library:AddToRegistry(Highlight, {
                    BackgroundColor3 = 'AccentColor';
                });

                local TabboxButtons = Library:Create('Frame', {
                    BackgroundTransparency = 1;
                    Position = UDim2.new(0, 0, 0, 1);
                    Size = UDim2.new(1, 0, 0, 18);
                    ZIndex = 5;
                    Parent = BoxInner;
                });

                Library:Create('UIListLayout', {
                    FillDirection = Enum.FillDirection.Horizontal;
                    HorizontalAlignment = Enum.HorizontalAlignment.Left;
                    SortOrder = Enum.SortOrder.LayoutOrder;
                    Parent = TabboxButtons;
                });

                function Tabbox:AddTab(Name)
                    local Tab = {};

                    local Button = Library:Create('Frame', {
                        BackgroundColor3 = Library.MainColor;
                        BorderColor3 = Color3.new(0, 0, 0);
                        Size = UDim2.new(0.5, 0, 1, 0);
                        ZIndex = 6;
                        Parent = TabboxButtons;
                    });

                    Library:AddToRegistry(Button, {
                        BackgroundColor3 = 'MainColor';
                    });

                    local ButtonLabel = Library:CreateLabel({
                        Size = UDim2.new(1, 0, 1, 0);
                        TextSize = 14;
                        Text = Name;
                        TextXAlignment = Enum.TextXAlignment.Center;
                        ZIndex = 7;
                        Parent = Button;
                    });

                    local Block = Library:Create('Frame', {
                        BackgroundColor3 = Library.BackgroundColor;
                        BorderSizePixel = 0;
                        Position = UDim2.new(0, 0, 1, 0);
                        Size = UDim2.new(1, 0, 0, 1);
                        Visible = false;
                        ZIndex = 9;
                        Parent = Button;
                    });

                    Library:AddToRegistry(Block, {
                        BackgroundColor3 = 'BackgroundColor';
                    });

                    local Container = Library:Create('Frame', {
                        BackgroundTransparency = 1;
                        Position = UDim2.new(0, 4, 0, 20);
                        Size = UDim2.new(1, -4, 1, -20);
                        ZIndex = 1;
                        Visible = false;
                        Parent = BoxInner;
                    });

                    Library:Create('UIListLayout', {
                        FillDirection = Enum.FillDirection.Vertical;
                        SortOrder = Enum.SortOrder.LayoutOrder;
                        Parent = Container;
                    });

                    function Tab:Show()
                        for _, Tab in next, Tabbox.Tabs do
                            Tab:Hide();
                        end;

                        Container.Visible = true;
                        Block.Visible = true;

                        Button.BackgroundColor3 = Library.BackgroundColor;
                        Library.RegistryMap[Button].Properties.BackgroundColor3 = 'BackgroundColor';

                        Tab:Resize();
                    end;

                    function Tab:Hide()
                        Container.Visible = false;
                        Block.Visible = false;

                        Button.BackgroundColor3 = Library.MainColor;
                        Library.RegistryMap[Button].Properties.BackgroundColor3 = 'MainColor';
                    end;

                    function Tab:Resize()
                        local TabCount = 0;

                        for _, Tab in next, Tabbox.Tabs do
                            TabCount = TabCount + 1;
                        end;

                        for _, Button in next, TabboxButtons:GetChildren() do
                            if not Button:IsA('UIListLayout') then
                                Button.Size = UDim2.new(1 / TabCount, 0, 1, 0);
                            end;
                        end;

                        if (not Container.Visible) then
                            return;
                        end;

                        local Size = 0;

                        for _, Element in next, Tab.Container:GetChildren() do
                            if (not Element:IsA('UIListLayout')) and Element.Visible then
                                Size = Size + Element.Size.Y.Offset;
                            end;
                        end;

                        BoxOuter.Size = UDim2.new(1, 0, 0, 20 + Size + 2 + 2);
                    end;

                    Button.InputBegan:Connect(function(Input)
                        if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                            Tab:Show();
                            Tab:Resize();
                        end;
                    end);

                    Tab.Container = Container;
                    Tabbox.Tabs[Name] = Tab;

                    setmetatable(Tab, BaseGroupbox);

                    Tab:AddBlank(3);
                    Tab:Resize();

                    -- Show first tab (number is 2 cus of the UIListLayout that also sits in that instance)
                    if #TabboxButtons:GetChildren() == 2 then
                        Tab:Show();
                    end;

                    return Tab;
                end;

                Tab.Tabboxes[Info.Name or ''] = Tabbox;

                return Tabbox;
            end;

            function Tab:AddLeftTabbox(Name)
                return Tab:AddTabbox({ Name = Name, Side = 1; });
            end;

            function Tab:AddRightTabbox(Name)
                return Tab:AddTabbox({ Name = Name, Side = 2; });
            end;

            TabButton.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                    Tab:ShowTab();
                end;
            end);

            -- This was the first tab added, so we show it by default.
            if #TabContainer:GetChildren() == 1 then
                Tab:ShowTab();
            end;

            Window.Tabs[Name] = Tab;
            return Tab;
        end;

        local ModalElement = Library:Create('TextButton', {
            BackgroundTransparency = 1;
            Size = UDim2.new(0, 0, 0, 0);
            Visible = false;
            Text = '';
            Modal = false;
            Parent = ScreenGui;
        });

        local TransparencyCache = {};
        local Toggled = false;
        local Fading = false;

        -- Enable free camera orbiting / panning with Right Click (and Middle Click) while menu is open
        Library:GiveSignal(InputService.InputBegan:Connect(function(input, gpe)
            if Toggled and (input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.MouseButton3) then
                InputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition;
            end;
        end));

        Library:GiveSignal(InputService.InputEnded:Connect(function(input, gpe)
            if Toggled and (input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.MouseButton3) then
                InputService.MouseBehavior = Enum.MouseBehavior.Default;
                InputService.MouseIconEnabled = true;
            end;
        end));

        function Library:Toggle()
            if Fading then
                return;
            end;

            local FadeTime = Config.MenuFadeTime;
            Fading = true;
            Toggled = (not Toggled);
            -- Keep Modal = false so Roblox CameraModule never pauses camera input/rotation
            ModalElement.Modal = false;

            if Toggled then
                Outer.Visible = true;

                task.spawn(function()
                    -- Keep mouse unlocked and native Roblox cursor visible while UI is open,
                    -- but allow camera rotation when Right Mouse Button is held down
                    InputService.MouseIconEnabled = true;
                    InputService.MouseBehavior = Enum.MouseBehavior.Default;

                    while Toggled and ScreenGui.Parent do
                        local isRmb = InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2);
                        local isMmb = InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton3);

                        if not isRmb and not isMmb then
                            if InputService.MouseBehavior ~= Enum.MouseBehavior.Default then
                                InputService.MouseBehavior = Enum.MouseBehavior.Default;
                            end;
                            if not InputService.MouseIconEnabled then
                                InputService.MouseIconEnabled = true;
                            end;
                        end;
                        RenderStepped:Wait();
                    end;
                end);
            else
                InputService.MouseBehavior = Enum.MouseBehavior.Default;
            end;

            for _, Desc in next, Outer:GetDescendants() do
                local Properties = {};

                if Desc:IsA('ImageLabel') then
                    table.insert(Properties, 'ImageTransparency');
                    table.insert(Properties, 'BackgroundTransparency');
                elseif Desc:IsA('TextLabel') or Desc:IsA('TextBox') then
                    table.insert(Properties, 'TextTransparency');
                elseif Desc:IsA('Frame') or Desc:IsA('ScrollingFrame') then
                    table.insert(Properties, 'BackgroundTransparency');
                elseif Desc:IsA('UIStroke') then
                    table.insert(Properties, 'Transparency');
                end;

                local Cache = TransparencyCache[Desc];

                if (not Cache) then
                    Cache = {};
                    TransparencyCache[Desc] = Cache;
                end;

                for _, Prop in next, Properties do
                    if not Cache[Prop] then
                        Cache[Prop] = Desc[Prop];
                    end;

                    if Cache[Prop] == 1 then
                        continue;
                    end;

                    TweenService:Create(Desc, TweenInfo.new(FadeTime, Enum.EasingStyle.Linear), { [Prop] = Toggled and Cache[Prop] or 1 }):Play();
                end;
            end;

            task.wait(FadeTime);

            Outer.Visible = Toggled;

            Fading = false;
        end

        Library:GiveSignal(InputService.InputBegan:Connect(function(Input, Processed)
            if type(Library.ToggleKeybind) == 'table' and Library.ToggleKeybind.Type == 'KeyPicker' then
                if Input.UserInputType == Enum.UserInputType.Keyboard and Input.KeyCode.Name == Library.ToggleKeybind.Value then
                    task.spawn(Library.Toggle)
                end
            elseif Input.KeyCode == Enum.KeyCode.RightControl or (Input.KeyCode == Enum.KeyCode.RightShift and (not Processed)) then
                task.spawn(Library.Toggle)
            end
        end))

        if Config.AutoShow then task.spawn(Library.Toggle) end

        Window.Holder = Outer;

        return Window;
    end;

    local function OnPlayerChange()
        local PlayerList = GetPlayersString();

        for _, Value in next, Options do
            if Value.Type == 'Dropdown' and Value.SpecialType == 'Player' then
                Value:SetValues(PlayerList);
            end;
        end;
    end;

    Players.PlayerAdded:Connect(OnPlayerChange);
    Players.PlayerRemoving:Connect(OnPlayerChange);

    Library.Toggles = Toggles
    Library.Options = Options

    pcall(function()
        if typeof(getgenv) == "function" then
            getgenv().Toggles = Toggles
            getgenv().Options = Options
        end
    end)
    pcall(function()
        _G.Toggles = Toggles
        _G.Options = Options
    end)
    pcall(function()
        shared.Toggles = Toggles
        shared.Options = Options
    end)

    return Library
    end)()



    local Players            = game:GetService("Players")
    local RunService         = game:GetService("RunService")
    local UserInputService   = game:GetService("UserInputService")
    local TweenService       = game:GetService("TweenService")
    local MarketplaceService = game:GetService("MarketplaceService")
    local CoreGui            = game:GetService("CoreGui")
    local Stats              = game:GetService("Stats")
    local HttpService        = game:GetService("HttpService")

    local LocalPlayer = Players.LocalPlayer
    if not LocalPlayer then
        local t0 = tick()
        repeat task.wait(0.05); LocalPlayer = Players.LocalPlayer
        until LocalPlayer or (tick() - t0 >= 3)
    end
    local player = LocalPlayer

    if not RunService:IsClient() or not player then
        error("[Melancholy] This is client code. Put it in a LocalScript under StarterPlayerScripts and press Play.", 0)
    end

    local Toggles = Library.Toggles
    local Options = Library.Options

    pcall(function()
        if typeof(getgenv) == "function" then
            getgenv().Toggles = Toggles
            getgenv().Options = Options
        end
    end)
    pcall(function()
        _G.Toggles = Toggles
        _G.Options = Options
    end)
    pcall(function()
        shared.Toggles = Toggles
        shared.Options = Options
    end)

    -- =========================================================================
    -- INLINED ROBUST THEMEMANAGER & SAVEMANAGER
    -- =========================================================================
    local ThemeManager = {}
    do
        ThemeManager.Folder = 'StreetLife'
        ThemeManager.Library = Library
        ThemeManager.BuiltInThemes = {
            ['Default']     = { 1,  { FontColor = "ffffff", MainColor = "1c1c1c", AccentColor = "0055ff", BackgroundColor = "141414", OutlineColor = "323232" } },
            ['BBot']        = { 2,  { FontColor = "ffffff", MainColor = "1e1e1e", AccentColor = "7e48a3", BackgroundColor = "232323", OutlineColor = "141414" } },
            ['Fatality']    = { 3,  { FontColor = "ffffff", MainColor = "1e1842", AccentColor = "c50754", BackgroundColor = "191335", OutlineColor = "3c355d" } },
            ['Jester']      = { 4,  { FontColor = "ffffff", MainColor = "242424", AccentColor = "db4467", BackgroundColor = "1c1c1c", OutlineColor = "373737" } },
            ['Mint']        = { 5,  { FontColor = "ffffff", MainColor = "242424", AccentColor = "3db488", BackgroundColor = "1c1c1c", OutlineColor = "373737" } },
            ['Tokyo Night'] = { 6,  { FontColor = "ffffff", MainColor = "191925", AccentColor = "6759b3", BackgroundColor = "16161f", OutlineColor = "323232" } },
            ['Ubuntu']      = { 7,  { FontColor = "ffffff", MainColor = "3e3e3e", AccentColor = "e2581e", BackgroundColor = "323232", OutlineColor = "191919" } },
            ['Quartz']      = { 8,  { FontColor = "ffffff", MainColor = "232330", AccentColor = "426e87", BackgroundColor = "1d1b26", OutlineColor = "27232f" } },
            ['Dracula']     = { 9,  { FontColor = "f8f8f2", MainColor = "44475a", AccentColor = "bd93f9", BackgroundColor = "282a36", OutlineColor = "6272a4" } },
            ['Synthwave']   = { 10, { FontColor = "ffffff", MainColor = "2a1a3e", AccentColor = "ff79c6", BackgroundColor = "1a0a2e", OutlineColor = "7c3aed" } },
            ['Ocean']       = { 11, { FontColor = "cdd6f4", MainColor = "1e3a5f", AccentColor = "00b4d8", BackgroundColor = "0d1b2a", OutlineColor = "1a4a7a" } },
            ['Rose Gold']   = { 12, { FontColor = "ffffff", MainColor = "3d2a2f", AccentColor = "e8927c", BackgroundColor = "2b1a1f", OutlineColor = "5a3a42" } },
            ['Neon Green']  = { 13, { FontColor = "ffffff", MainColor = "0a1a0a", AccentColor = "39ff14", BackgroundColor = "050f05", OutlineColor = "1a3a1a" } },
            ['Crimson']     = { 14, { FontColor = "ffffff", MainColor = "2a0a0a", AccentColor = "ff2244", BackgroundColor = "1a0505", OutlineColor = "5a1a1a" } },
            ['Cyberpunk']   = { 15, { FontColor = "ffffff", MainColor = "1a1a2e", AccentColor = "fcee09", BackgroundColor = "16213e", OutlineColor = "0f3460" } },
            ['Lavender']    = { 16, { FontColor = "ffffff", MainColor = "2d2340", AccentColor = "c084fc", BackgroundColor = "1e1631", OutlineColor = "4a3870" } },
            ['Mocha']          = { 17, { FontColor = "cdd6f4", MainColor = "313244", AccentColor = "cba6f7", BackgroundColor = "1e1e2e", OutlineColor = "45475a" } },
            ['Midnight']       = { 18, { FontColor = "e2e8f0", MainColor = "1e293b", AccentColor = "38bdf8", BackgroundColor = "0f172a", OutlineColor = "334155" } },
            ['Nord']           = { 19, { FontColor = "eceff4", MainColor = "2e3440", AccentColor = "88c0d0", BackgroundColor = "242933", OutlineColor = "434c5e" } },
            ['Solarized Dark'] = { 20, { FontColor = "93a1a1", MainColor = "073642", AccentColor = "268bd2", BackgroundColor = "002b36", OutlineColor = "586e75" } },
            ['Monokai']        = { 21, { FontColor = "f8f8f2", MainColor = "272822", AccentColor = "a6e22e", BackgroundColor = "1e1f1c", OutlineColor = "49483e" } },
            ['Gruvbox']        = { 22, { FontColor = "ebdbb2", MainColor = "3c3836", AccentColor = "fe8019", BackgroundColor = "282828", OutlineColor = "504945" } },
            ['Emerald']        = { 23, { FontColor = "e6f4ea", MainColor = "0d2818", AccentColor = "10b981", BackgroundColor = "051b11", OutlineColor = "1b4332" } },
            ['Amethyst']       = { 24, { FontColor = "f3e8ff", MainColor = "2e1065", AccentColor = "a855f7", BackgroundColor = "1e053a", OutlineColor = "4c1d95" } },
            ['Sunset']         = { 25, { FontColor = "fff7ed", MainColor = "431407", AccentColor = "f97316", BackgroundColor = "270a04", OutlineColor = "7c2d12" } },
            ['Blood Moon']     = { 26, { FontColor = "fef2f2", MainColor = "2b0a0d", AccentColor = "dc2626", BackgroundColor = "180406", OutlineColor = "59141b" } },
            ['Coffee']         = { 27, { FontColor = "f5ebe0", MainColor = "362419", AccentColor = "d4a373", BackgroundColor = "241710", OutlineColor = "543828" } },
            ['Vaporwave']      = { 28, { FontColor = "fdf4ff", MainColor = "231942", AccentColor = "f43f5e", BackgroundColor = "170f2e", OutlineColor = "5e3370" } },
        }

        local function getOptions(self)
            if self and self.Library and self.Library.Options then
                return self.Library.Options
            end
            if Options then
                return Options
            end
            if typeof(getgenv) == "function" then
                local genv = getgenv()
                if genv and genv.Options then return genv.Options end
            end
            if _G and _G.Options then return _G.Options end
            if shared and shared.Options then return shared.Options end
            return {}
        end

        function ThemeManager:RawWriteFile(path, data)
            pcall(function()
                if typeof(writefile) == "function" then
                    writefile(path, data)
                end
            end)
        end

        function ThemeManager:RawReadFile(path)
            local ok, res = pcall(function()
                if typeof(isfile) == "function" and isfile(path) and typeof(readfile) == "function" then
                    return readfile(path)
                end
                return nil
            end)
            return ok and res or nil
        end

        function ThemeManager:ApplyTheme(theme)
            local opts = getOptions(self)
            local customThemeData = self:GetCustomTheme(theme)
            local data = customThemeData or self.BuiltInThemes[theme]

            if not data then return end

            local scheme = customThemeData or data[2]
            for idx, col in next, scheme do
                local colorVal = typeof(col) == "Color3" and col or Color3.fromHex(tostring(col))
                if self.Library then
                    self.Library[idx] = colorVal
                end
                if opts and opts[idx] and opts[idx].SetValueRGB then
                    opts[idx]:SetValueRGB(colorVal)
                end
            end

            self:ThemeUpdate()
        end

        function ThemeManager:ThemeUpdate()
            local opts = getOptions(self)
            local fields = { "FontColor", "MainColor", "AccentColor", "BackgroundColor", "OutlineColor" }
            for _, field in next, fields do
                if opts and opts[field] and opts[field].Value and self.Library then
                    self.Library[field] = opts[field].Value
                end
            end

            if self.Library then
                if self.Library.GetDarkerColor and self.Library.AccentColor then
                    self.Library.AccentColorDark = self.Library:GetDarkerColor(self.Library.AccentColor)
                end
                if self.Library.UpdateColorsUsingRegistry then
                    self.Library:UpdateColorsUsingRegistry()
                end
            end
        end

        function ThemeManager:LoadDefault()
            local theme = 'Default'
            local content = self:RawReadFile(self.Folder .. '/themes/default.txt')
            local isDefault = true

            if content and content ~= '' then
                if self.BuiltInThemes[content] then
                    theme = content
                elseif self:GetCustomTheme(content) then
                    theme = content
                    isDefault = false
                end
            end

            local opts = getOptions(self)
            local listOpt = opts and opts.ThemeManager_ThemeList
            if isDefault and listOpt and listOpt.SetValue then
                pcall(function() listOpt:SetValue(theme) end)
                pcall(function() self:ApplyTheme(theme) end)
            else
                self:ApplyTheme(theme)
            end
        end

        function ThemeManager:SaveDefault(theme)
            if not theme then return end
            self:RawWriteFile(self.Folder .. '/themes/default.txt', tostring(theme))
        end

        function ThemeManager:GetCustomTheme(file)
            if not file then return nil end
            local path = self.Folder .. '/themes/' .. file .. (file:sub(-5) == '.json' and '' or '.json')
            local data = self:RawReadFile(path)
            if not data then return nil end
            local success, decoded = pcall(function()
                return HttpService:JSONDecode(data)
            end)
            return success and decoded or nil
        end

        function ThemeManager:SaveCustomTheme(file)
            if not file or file:gsub(' ', '') == '' then
                if self.Library and self.Library.Notify then
                    self.Library:Notify('Invalid file name for theme (empty)', 3)
                end
                return
            end

            local opts = getOptions(self)
            local theme = {}
            local fields = { "FontColor", "MainColor", "AccentColor", "BackgroundColor", "OutlineColor" }

            for _, field in next, fields do
                if opts and opts[field] and opts[field].Value and opts[field].Value.ToHex then
                    theme[field] = opts[field].Value:ToHex()
                elseif self.Library and self.Library[field] and self.Library[field].ToHex then
                    theme[field] = self.Library[field]:ToHex()
                end
            end

            local jsonOk, encoded = pcall(function()
                return HttpService:JSONEncode(theme)
            end)
            if jsonOk and encoded then
                self:RawWriteFile(self.Folder .. '/themes/' .. file .. '.json', encoded)
                if self.Library and self.Library.Notify then
                    self.Library:Notify(string.format('Saved custom theme %q', file), 3)
                end
            end
        end

        function ThemeManager:ReloadCustomThemes()
            local out = {}
            pcall(function()
                if typeof(listfiles) == "function" and typeof(isfolder) == "function" and isfolder(self.Folder .. '/themes') then
                    local list = listfiles(self.Folder .. '/themes')
                    for i = 1, #list do
                        local file = list[i]
                        if file:sub(-5) == '.json' then
                            local name = file:match("([^/\\]+)%.json$")
                            if name and name ~= '' then
                                table.insert(out, name)
                            end
                        end
                    end
                end
            end)
            return out
        end

        function ThemeManager:SetLibrary(lib)
            self.Library = lib
        end

        function ThemeManager:BuildFolderTree()
            pcall(function()
                if typeof(isfolder) == "function" and typeof(makefolder) == "function" then
                    local parts = self.Folder:split('/')
                    for idx = 1, #parts do
                        local sub = table.concat(parts, '/', 1, idx)
                        if not isfolder(sub) then makefolder(sub) end
                    end
                    if not isfolder(self.Folder .. '/themes') then makefolder(self.Folder .. '/themes') end
                    if not isfolder(self.Folder .. '/settings') then makefolder(self.Folder .. '/settings') end
                end
            end)
        end

        function ThemeManager:SetFolder(folder)
            self.Folder = folder
            self:BuildFolderTree()
        end

        function ThemeManager:CreateGroupBox(tab)
            assert(self.Library, 'Must set ThemeManager.Library first!')
            return tab:AddLeftGroupbox('Themes')
        end

        function ThemeManager:ApplyToTab(tab)
            assert(self.Library, 'Must set ThemeManager.Library first!')
            local groupbox = self:CreateGroupBox(tab)
            self:CreateThemeManager(groupbox)
        end

        function ThemeManager:ApplyToGroupbox(groupbox)
            assert(self.Library, 'Must set ThemeManager.Library first!')
            self:CreateThemeManager(groupbox)
        end

        function ThemeManager:CreateThemeManager(groupbox)
            local opts = getOptions(self)

            groupbox:AddLabel('Background color'):AddColorPicker('BackgroundColor', { Default = self.Library.BackgroundColor })
            groupbox:AddLabel('Main color'):AddColorPicker('MainColor', { Default = self.Library.MainColor })
            groupbox:AddLabel('Accent color'):AddColorPicker('AccentColor', { Default = self.Library.AccentColor })
            groupbox:AddLabel('Outline color'):AddColorPicker('OutlineColor', { Default = self.Library.OutlineColor })
            groupbox:AddLabel('Font color'):AddColorPicker('FontColor', { Default = self.Library.FontColor })

            local ThemesArray = {}
            for Name in next, self.BuiltInThemes do
                table.insert(ThemesArray, Name)
            end
            table.sort(ThemesArray, function(a, b) return self.BuiltInThemes[a][1] < self.BuiltInThemes[b][1] end)

            groupbox:AddDivider()
            groupbox:AddDropdown('ThemeManager_ThemeList', { Text = 'Theme list', Values = ThemesArray, Default = 1 })

            groupbox:AddButton('Set as default', function()
                local currentOpts = getOptions(self)
                local listOpt = currentOpts and currentOpts.ThemeManager_ThemeList
                local val = listOpt and listOpt.Value
                if val then
                    self:SaveDefault(val)
                    if self.Library and self.Library.Notify then
                        self.Library:Notify(string.format('Set default theme to %q', val))
                    end
                end
            end)

            local listOpt = opts and opts.ThemeManager_ThemeList
            if listOpt and listOpt.OnChanged then
                listOpt:OnChanged(function()
                    local currentOpts = getOptions(self)
                    local currentVal = currentOpts and currentOpts.ThemeManager_ThemeList and currentOpts.ThemeManager_ThemeList.Value
                    if currentVal then
                        self:ApplyTheme(currentVal)
                    end
                end)
            end

            self:LoadDefault()

            local function UpdateTheme()
                self:ThemeUpdate()
            end

            local optBg = opts and opts.BackgroundColor
            local optMain = opts and opts.MainColor
            local optAccent = opts and opts.AccentColor
            local optOutline = opts and opts.OutlineColor
            local optFont = opts and opts.FontColor

            if optBg and optBg.OnChanged then optBg:OnChanged(UpdateTheme) end
            if optMain and optMain.OnChanged then optMain:OnChanged(UpdateTheme) end
            if optAccent and optAccent.OnChanged then optAccent:OnChanged(UpdateTheme) end
            if optOutline and optOutline.OnChanged then optOutline:OnChanged(UpdateTheme) end
            if optFont and optFont.OnChanged then optFont:OnChanged(UpdateTheme) end
        end

        ThemeManager:BuildFolderTree()
    end

    local SaveManager = {}
    do
        SaveManager.Folder = 'StreetLife/configs'
        SaveManager.Ignore = {}
        SaveManager.Library = Library

        local function getToggles(self)
            if self and self.Library and self.Library.Toggles then return self.Library.Toggles end
            if Toggles then return Toggles end
            if typeof(getgenv) == "function" and getgenv().Toggles then return getgenv().Toggles end
            if _G and _G.Toggles then return _G.Toggles end
            return {}
        end

        local function getOptions(self)
            if self and self.Library and self.Library.Options then return self.Library.Options end
            if Options then return Options end
            if typeof(getgenv) == "function" and getgenv().Options then return getgenv().Options end
            if _G and _G.Options then return _G.Options end
            return {}
        end

        function SaveManager:RawWriteFile(path, data)
            pcall(function()
                if typeof(writefile) == "function" then
                    writefile(path, data)
                end
            end)
        end

        function SaveManager:RawReadFile(path)
            local ok, res = pcall(function()
                if typeof(isfile) == "function" and isfile(path) and typeof(readfile) == "function" then
                    return readfile(path)
                end
                return nil
            end)
            return ok and res or nil
        end

        SaveManager.Parser = {
            Toggle = {
                Save = function(idx, object) 
                    return { type = 'Toggle', idx = idx, value = object.Value } 
                end,
                Load = function(idx, data, self)
                    local currentToggles = getToggles(self)
                    if currentToggles[idx] and currentToggles[idx].SetValue then 
                        currentToggles[idx]:SetValue(data.value)
                    end
                end,
            },
            Slider = {
                Save = function(idx, object)
                    return { type = 'Slider', idx = idx, value = tostring(object.Value) }
                end,
                Load = function(idx, data, self)
                    local currentOpts = getOptions(self)
                    if currentOpts[idx] and currentOpts[idx].SetValue then 
                        currentOpts[idx]:SetValue(data.value)
                    end
                end,
            },
            Dropdown = {
                Save = function(idx, object)
                    return { type = 'Dropdown', idx = idx, value = object.Value, mutli = object.Multi }
                end,
                Load = function(idx, data, self)
                    local currentOpts = getOptions(self)
                    if currentOpts[idx] and currentOpts[idx].SetValue then 
                        currentOpts[idx]:SetValue(data.value)
                    end
                end,
            },
            ColorPicker = {
                Save = function(idx, object)
                    return { type = 'ColorPicker', idx = idx, value = object.Value:ToHex(), transparency = object.Transparency }
                end,
                Load = function(idx, data, self)
                    local currentOpts = getOptions(self)
                    if currentOpts[idx] and currentOpts[idx].SetValueRGB then 
                        currentOpts[idx]:SetValueRGB(Color3.fromHex(data.value), data.transparency)
                    end
                end,
            },
            KeyPicker = {
                Save = function(idx, object)
                    return { type = 'KeyPicker', idx = idx, mode = object.Mode, key = object.Value }
                end,
                Load = function(idx, data, self)
                    local currentOpts = getOptions(self)
                    if currentOpts[idx] and currentOpts[idx].SetValue then 
                        currentOpts[idx]:SetValue({ data.key, data.mode })
                    end
                end,
            },
            Input = {
                Save = function(idx, object)
                    return { type = 'Input', idx = idx, text = object.Value }
                end,
                Load = function(idx, data, self)
                    local currentOpts = getOptions(self)
                    if currentOpts[idx] and type(data.text) == 'string' and currentOpts[idx].SetValue then
                        currentOpts[idx]:SetValue(data.text)
                    end
                end,
            },
        }

        function SaveManager:SetIgnoreIndexes(list)
            for _, key in next, list do
                self.Ignore[key] = true
            end
        end

        function SaveManager:SetFolder(folder)
            self.Folder = folder
            self:BuildFolderTree()
        end

        function SaveManager:Save(name)
            if not name or name == '' then
                return false, 'no config file is selected'
            end

            local fullPath = self.Folder .. '/settings/' .. name .. '.json'
            local data = { objects = {} }
            local currentToggles = getToggles(self)
            local currentOpts = getOptions(self)

            for idx, toggle in next, currentToggles do
                if self.Ignore[idx] then continue end
                if toggle and toggle.Type and self.Parser[toggle.Type] then
                    table.insert(data.objects, self.Parser[toggle.Type].Save(idx, toggle))
                end
            end

            for idx, option in next, currentOpts do
                if self.Ignore[idx] then continue end
                if option and option.Type and self.Parser[option.Type] then
                    table.insert(data.objects, self.Parser[option.Type].Save(idx, option))
                end
            end

            local success, encoded = pcall(function() return HttpService:JSONEncode(data) end)
            if not success or not encoded then
                return false, 'failed to encode data'
            end

            self:RawWriteFile(fullPath, encoded)
            return true
        end

        function SaveManager:Load(name)
            if not name or name == '' then
                return false, 'no config file is selected'
            end

            local file = self.Folder .. '/settings/' .. name .. '.json'
            local data = self:RawReadFile(file)
            if not data then return false, 'invalid file' end

            local success, decoded = pcall(function() return HttpService:JSONDecode(data) end)
            if not success or not decoded or not decoded.objects then return false, 'decode error' end

            for _, option in next, decoded.objects do
                if option and option.type and self.Parser[option.type] then
                    task.spawn(function()
                        pcall(function() self.Parser[option.type].Load(option.idx, option, self) end)
                    end)
                end
            end

            return true
        end

        function SaveManager:IgnoreThemeSettings()
            self:SetIgnoreIndexes({ 
                "BackgroundColor", "MainColor", "AccentColor", "OutlineColor", "FontColor",
                "ThemeManager_ThemeList", 'ThemeManager_CustomThemeList', 'ThemeManager_CustomThemeName',
            })
        end

        function SaveManager:BuildFolderTree()
            pcall(function()
                if typeof(isfolder) == "function" and typeof(makefolder) == "function" then
                    local paths = { self.Folder, self.Folder .. '/themes', self.Folder .. '/settings' }
                    for i = 1, #paths do
                        local str = paths[i]
                        if not isfolder(str) then makefolder(str) end
                    end
                end
            end)
        end

        function SaveManager:RefreshConfigList()
            local out = {}
            pcall(function()
                if typeof(listfiles) == "function" and typeof(isfolder) == "function" and isfolder(self.Folder .. '/settings') then
                    local list = listfiles(self.Folder .. '/settings')
                    for i = 1, #list do
                        local file = list[i]
                        if file:sub(-5) == '.json' then
                            local name = file:match("([^/\\]+)%.json$")
                            if name and name ~= '' then
                                table.insert(out, name)
                            end
                        end
                    end
                end
            end)
            return out
        end

        function SaveManager:SetLibrary(library)
            self.Library = library
        end

        function SaveManager:LoadAutoloadConfig()
            local file = self.Folder .. '/settings/autoload.txt'
            local name = self:RawReadFile(file)
            if name and name ~= '' then
                local success, err = self:Load(name)
                if success then
                    if self.Library and self.Library.Notify then
                        self.Library:Notify(string.format('Auto loaded config %q', name))
                    end
                end
            end
        end

        function SaveManager:BuildConfigSection(tab)
            assert(self.Library, 'Must set SaveManager.Library')

            local section = tab:AddRightGroupbox('Configuration')

            section:AddInput('SaveManager_ConfigName', { Text = 'Config name' })
            section:AddDropdown('SaveManager_ConfigList', { Text = 'Config list', Values = self:RefreshConfigList(), AllowNull = true })
            section:AddDivider()

            section:AddButton('Create config', function()
                local currentOpts = getOptions(self)
                local name = currentOpts and currentOpts.SaveManager_ConfigName and currentOpts.SaveManager_ConfigName.Value

                if not name or name:gsub(' ', '') == '' then 
                    if self.Library and self.Library.Notify then
                        return self.Library:Notify('Invalid config name (empty)', 2)
                    end
                    return
                end

                local success, err = self:Save(name)
                if not success then
                    if self.Library and self.Library.Notify then
                        return self.Library:Notify('Failed to save config: ' .. tostring(err))
                    end
                    return
                end

                if self.Library and self.Library.Notify then
                    self.Library:Notify(string.format('Created config %q', name))
                end

                local configList = currentOpts and currentOpts.SaveManager_ConfigList
                if configList and configList.SetValues then
                    configList:SetValues(self:RefreshConfigList())
                    configList:SetValue(nil)
                end
            end):AddButton('Load config', function()
                local currentOpts = getOptions(self)
                local name = currentOpts and currentOpts.SaveManager_ConfigList and currentOpts.SaveManager_ConfigList.Value

                local success, err = self:Load(name)
                if not success then
                    if self.Library and self.Library.Notify then
                        return self.Library:Notify('Failed to load config: ' .. tostring(err))
                    end
                    return
                end

                if self.Library and self.Library.Notify then
                    self.Library:Notify(string.format('Loaded config %q', name))
                end
            end)

            section:AddButton('Overwrite config', function()
                local currentOpts = getOptions(self)
                local name = currentOpts and currentOpts.SaveManager_ConfigList and currentOpts.SaveManager_ConfigList.Value

                local success, err = self:Save(name)
                if not success then
                    if self.Library and self.Library.Notify then
                        return self.Library:Notify('Failed to overwrite config: ' .. tostring(err))
                    end
                    return
                end

                if self.Library and self.Library.Notify then
                    self.Library:Notify(string.format('Overwrote config %q', name))
                end
            end)

            section:AddButton('Refresh list', function()
                local currentOpts = getOptions(self)
                local configList = currentOpts and currentOpts.SaveManager_ConfigList
                if configList and configList.SetValues then
                    configList:SetValues(self:RefreshConfigList())
                    configList:SetValue(nil)
                end
            end)

            section:AddButton('Set as autoload', function()
                local currentOpts = getOptions(self)
                local name = currentOpts and currentOpts.SaveManager_ConfigList and currentOpts.SaveManager_ConfigList.Value
                if name and name ~= '' then
                    self:RawWriteFile(self.Folder .. '/settings/autoload.txt', name)
                    if SaveManager.AutoloadLabel and SaveManager.AutoloadLabel.SetText then
                        SaveManager.AutoloadLabel:SetText('Current autoload config: ' .. name)
                    end
                    if self.Library and self.Library.Notify then
                        self.Library:Notify(string.format('Set %q to auto load', name))
                    end
                end
            end)

            SaveManager.AutoloadLabel = section:AddLabel('Current autoload config: none', true)

            local autoName = self:RawReadFile(self.Folder .. '/settings/autoload.txt')
            if autoName and autoName ~= '' and SaveManager.AutoloadLabel and SaveManager.AutoloadLabel.SetText then
                SaveManager.AutoloadLabel:SetText('Current autoload config: ' .. autoName)
            end

            SaveManager:SetIgnoreIndexes({ 'SaveManager_ConfigList', 'SaveManager_ConfigName' })
        end

        SaveManager:BuildFolderTree()
    end

    local DEBUG = true

    local function trace(message)
        if DEBUG then
            print("[Melancholy] " .. message)
        end
    end

    trace("library loaded")

    local CONFIG = {
        Title = "Melancholy",
        Game = "Street Life Remastered",
        Theme = "Street", -- Street | Emerald | Ice | Blood
        Build = "2026-11-07",
        AmmoMax = 999,
        StaminaMax = 100,
        Interval = 0.25, -- seconds between enforcement passes
    }

    local AMMO_KEYWORDS = { "ammo", "clip", "magazine", "mag" }
    local STAMINA_KEYWORDS = { "stamina", "energy", "endurance", "sprint", "stam", "breath" }
    local RECOIL_KEYWORDS = { "recoil", "kick", "shake", "sway" }
    local WEAPON_KEYWORDS = { "weapon", "gun", "firearm", "pistol", "rifle", "shotgun", "shoot", "reload", "ammo", "mag" }

    local FLAGS = { "InfiniteAmmo", "NoRecoil", "FastReload", "InfiniteStamina" }

    -- Shown in the menu and in the watermark.
    local userName = player.Name
    if player.DisplayName ~= player.Name then
        userName = string.format("%s (@%s)", player.DisplayName, player.Name)
    end
    local gameName = CONFIG.Game
    local placeName = game.Name

    -- Filled in further down (it needs the keyword matcher); the Scan button calls it.
    local scanForNames

    local camera = workspace.CurrentCamera or workspace:FindFirstChildOfClass("Camera")
    local defaultFOV = camera and camera.FieldOfView or 70

    -- =========================================================================
    -- LOADING ANIMATION
    -- =========================================================================
    -- GetProductInfo fetched once below; reused everywhere to avoid multiple network calls.
    local GameName = nil
    local OperatorName = LocalPlayer and LocalPlayer.Name or "Operator"
    pcall(function()
        if game.PlaceId and game.PlaceId > 0 then
            local productInfo = MarketplaceService:GetProductInfo(game.PlaceId)
            if productInfo and type(productInfo.Name) == "string" and #productInfo.Name > 0 then
                GameName = productInfo.Name
            end
        end
    end)

    local function getSafeUIParent()
        if typeof(gethui) == "function" then
            local ok, r = pcall(gethui)
            if ok and r then return r end
        end
        if typeof(get_hidden_gui) == "function" then
            local ok, r = pcall(get_hidden_gui)
            if ok and r then return r end
        end

        return LocalPlayer and (LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 5))
    end

    local function PlayStormIntro(onComplete)
        local parent = getSafeUIParent()
        if not parent then
            if onComplete then onComplete() end
            return
        end

        local screenGui = Instance.new("ScreenGui")
        screenGui.Name           = "Storm_Intro"
        screenGui.ResetOnSpawn   = false
        screenGui.DisplayOrder   = 999999
        screenGui.IgnoreGuiInset = true
        pcall(function()
            if typeof(protectgui) == "function" then
                protectgui(screenGui)
            elseif typeof(protect_gui) == "function" then
                protect_gui(screenGui)
            elseif syn and syn.protect_gui then
                syn.protect_gui(screenGui)
            end
        end)
        screenGui.Parent         = parent

        local bg = Instance.new("Frame")
        bg.Name                   = "Background"
        bg.Size                   = UDim2.new(1, 0, 1, 0)
        bg.BackgroundColor3       = Color3.fromRGB(10, 11, 14)
        bg.BackgroundTransparency = 0
        bg.BorderSizePixel        = 0
        bg.ZIndex                 = 1
        bg.Parent                 = screenGui

        local vignette = Instance.new("ImageLabel")
        vignette.Size                   = UDim2.new(1, 0, 1, 0)
        vignette.BackgroundTransparency = 1
        vignette.Image                  = "rbxassetid://6015897843"
        vignette.ImageColor3            = Color3.fromRGB(55, 30, 80)
        vignette.ImageTransparency      = 0.35
        vignette.ZIndex                 = 2
        vignette.Parent                 = bg

        local centerCard = Instance.new("Frame")
        centerCard.Size               = UDim2.new(0, 480, 0, 240)
        centerCard.AnchorPoint        = Vector2.new(0.5, 0.5)
        centerCard.Position           = UDim2.new(0.5, 0, 0.5, 0)
        centerCard.BackgroundTransparency = 1
        centerCard.ZIndex             = 10
        centerCard.Parent             = bg

        local welcomeLabel = Instance.new("TextLabel")
        welcomeLabel.Size               = UDim2.new(1, 0, 0, 22)
        welcomeLabel.Position           = UDim2.new(0, 0, 0, 10)
        welcomeLabel.BackgroundTransparency = 1
        welcomeLabel.Font               = Enum.Font.GothamMedium
        welcomeLabel.Text               = "W E L C O M E   T O"
        welcomeLabel.TextColor3         = Color3.fromRGB(180, 140, 255)
        welcomeLabel.TextSize           = 13
        welcomeLabel.TextTransparency   = 1
        welcomeLabel.ZIndex             = 11
        welcomeLabel.Parent             = centerCard

        local titleLabel = Instance.new("TextLabel")
        titleLabel.Size               = UDim2.new(1, 0, 0, 46)
        titleLabel.Position           = UDim2.new(0, 0, 0, 36)
        titleLabel.BackgroundTransparency = 1
        titleLabel.Font               = Enum.Font.GothamBold
        titleLabel.Text               = "S T O R M . E X E"
        titleLabel.TextColor3         = Color3.fromRGB(255, 255, 255)
        titleLabel.TextSize           = 32
        titleLabel.TextTransparency   = 1
        titleLabel.ZIndex             = 11
        titleLabel.Parent             = centerCard

        local subtitleLabel = Instance.new("TextLabel")
        subtitleLabel.Size               = UDim2.new(1, 0, 0, 20)
        subtitleLabel.Position           = UDim2.new(0, 0, 0, 86)
        subtitleLabel.BackgroundTransparency = 1
        subtitleLabel.Font               = Enum.Font.Gotham
        subtitleLabel.Text               = string.upper(gameName or GameName or "STREET LIFE REMASTERED") .. " | TACTICAL SUITE"
        subtitleLabel.TextColor3         = Color3.fromRGB(110, 125, 150)
        subtitleLabel.TextSize           = 11
        subtitleLabel.TextTransparency   = 1
        subtitleLabel.ZIndex             = 11
        subtitleLabel.Parent             = centerCard

        local userTag = Instance.new("TextLabel")
        userTag.Size               = UDim2.new(1, 0, 0, 20)
        userTag.Position           = UDim2.new(0, 0, 0, 108)
        userTag.BackgroundTransparency = 1
        userTag.Font               = Enum.Font.GothamBold
        userTag.Text               = "Made by AceX530"
        userTag.TextColor3         = Color3.fromRGB(168, 85, 247)
        userTag.TextSize           = 11
        userTag.TextTransparency   = 1
        userTag.ZIndex             = 11
        userTag.Parent             = centerCard

        local barTrack = Instance.new("Frame")
        barTrack.Size               = UDim2.new(0.85, 0, 0, 6)
        barTrack.AnchorPoint        = Vector2.new(0.5, 0)
        barTrack.Position           = UDim2.new(0.5, 0, 0, 150)
        barTrack.BackgroundColor3   = Color3.fromRGB(24, 27, 34)
        barTrack.BorderSizePixel    = 0
        barTrack.BackgroundTransparency = 1
        barTrack.ZIndex             = 11
        barTrack.Parent             = centerCard
        Instance.new("UICorner", barTrack).CornerRadius = UDim.new(1, 0)

        local barFill = Instance.new("Frame")
        barFill.Size             = UDim2.new(0, 0, 1, 0)
        barFill.BackgroundColor3 = Color3.fromRGB(168, 85, 247)
        barFill.BorderSizePixel  = 0
        barFill.ZIndex           = 12
        barFill.Parent           = barTrack
        Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)

        local statusLabel = Instance.new("TextLabel")
        statusLabel.Size               = UDim2.new(1, 0, 0, 18)
        statusLabel.Position           = UDim2.new(0, 0, 0, 168)
        statusLabel.BackgroundTransparency = 1
        statusLabel.Font               = Enum.Font.Gotham
        statusLabel.Text               = "Initializing environment..."
        statusLabel.TextColor3         = Color3.fromRGB(160, 175, 195)
        statusLabel.TextSize           = 11
        statusLabel.TextTransparency   = 1
        statusLabel.ZIndex             = 11
        statusLabel.Parent             = centerCard

        local finished = false
        task.delay(4.5, function()
            if not finished and screenGui and screenGui.Parent then
                finished = true
                pcall(function() screenGui:Destroy() end)
                if onComplete then onComplete() end
            end
        end)

        task.spawn(function()
            local ok, err = pcall(function()
                local fast = TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
                TweenService:Create(welcomeLabel, fast, { TextTransparency = 0 }):Play()
                task.wait(0.1)
                TweenService:Create(titleLabel, fast, { TextTransparency = 0 }):Play()
                task.wait(0.1)
                TweenService:Create(subtitleLabel, fast, { TextTransparency = 0 }):Play()
                TweenService:Create(userTag, fast, { TextTransparency = 0 }):Play()
                task.wait(0.1)
                TweenService:Create(barTrack, fast, { BackgroundTransparency = 0 }):Play()
                TweenService:Create(statusLabel, fast, { TextTransparency = 0 }):Play()

                local function advance(pct, msg, dur)
                    statusLabel.Text = msg
                    TweenService:Create(barFill, TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
                        Size = UDim2.new(pct, 0, 1, 0)
                    }):Play()
                    task.wait(dur)
                end

                if not game:IsLoaded() then
                    advance(0.25, "Waiting for game assets...", 0.4)
                    local t0 = tick()
                    repeat task.wait(0.05) until game:IsLoaded() or (tick() - t0 >= 2)
                else
                    advance(0.25, "Synchronizing engine physics...", 0.3)
                end

                advance(0.60, "Scanning hierarchy...", 0.35)
                if not (LocalPlayer and LocalPlayer.Character) then
                    local t0 = tick()
                    repeat task.wait(0.05)
                    until (LocalPlayer and LocalPlayer.Character) or (tick() - t0 >= 2)
                end
                task.wait(0.05)

                advance(0.90, "Calibrating ESP & visuals...", 0.3)
                advance(1.00, "Ready! Welcome, " .. (OperatorName or "Operator"), 0.25)
                task.wait(0.15)

                local fadeInfo = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
                TweenService:Create(bg, fadeInfo, { BackgroundTransparency = 1 }):Play()
                TweenService:Create(vignette, fadeInfo, { ImageTransparency = 1 }):Play()
                TweenService:Create(welcomeLabel, fadeInfo, { TextTransparency = 1 }):Play()
                TweenService:Create(titleLabel, fadeInfo, { TextTransparency = 1 }):Play()
                TweenService:Create(subtitleLabel, fadeInfo, { TextTransparency = 1 }):Play()
                TweenService:Create(userTag, fadeInfo, { TextTransparency = 1 }):Play()
                TweenService:Create(barTrack, fadeInfo, { BackgroundTransparency = 1 }):Play()
                TweenService:Create(barFill, fadeInfo, { BackgroundTransparency = 1 }):Play()
                local fs = TweenService:Create(statusLabel, fadeInfo, { TextTransparency = 1 })
                fs:Play(); fs.Completed:Wait()
            end)

            if not ok then
                warn("[PlayStormIntro] Intro error:", err)
            end

            finished = true
            pcall(function() screenGui:Destroy() end)
            if onComplete then onComplete() end
        end)
    end

    local function CreateRainbowStarsController(parentContainer, isActiveFn, zIndex)
        if not parentContainer then return nil end

        local starsLayer = Instance.new("Frame")
        starsLayer.Name = "Melancholy_RainbowStars"
        starsLayer.Size = UDim2.new(1, 0, 1, 0)
        starsLayer.BackgroundTransparency = 1
        starsLayer.ClipsDescendants = true
        starsLayer.ZIndex = zIndex or 0
        starsLayer.Visible = true
        starsLayer.Parent = parentContainer

        local activeStars = {}
        local twinkleStars = {}
        local alive = true
        local lastSpawn = 0
        local nextInterval = 0.16
        local lastTwinkle = 0
        local burstDone = false

        local function spawnTwinkle()
            if not alive or not starsLayer.Parent then return end
            if #twinkleStars >= 28 then return end

            local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
            local sz = math.random(2, 4)
            local baseZ = zIndex or 0
            local hueOffset = math.random()
            local life = math.random(25, 55) / 10

            local dot = Instance.new("Frame")
            dot.Size = UDim2.fromOffset(sz, sz)
            dot.AnchorPoint = Vector2.new(0.5, 0.5)
            dot.Position = UDim2.fromOffset(math.random(10, math.max(20, vp.X - 10)), math.random(10, math.max(20, vp.Y - 10)))
            dot.BackgroundColor3 = Color3.fromHSV(hueOffset, 0.25, 1)
            dot.BackgroundTransparency = 1
            dot.BorderSizePixel = 0
            dot.ZIndex = baseZ
            dot.Parent = starsLayer
            Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

            local entry = { dot = dot, hueOffset = hueOffset }
            table.insert(twinkleStars, entry)

            local peakAlpha = math.random(15, 55) / 100
            TweenService:Create(dot, TweenInfo.new(life * 0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
                BackgroundTransparency = peakAlpha,
            }):Play()
            task.delay(life * 0.55, function()
                if dot.Parent then
                    TweenService:Create(dot, TweenInfo.new(life * 0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
                        BackgroundTransparency = 1,
                    }):Play()
                end
            end)
            task.delay(life + 0.05, function()
                for idx, item in ipairs(twinkleStars) do
                    if item == entry then table.remove(twinkleStars, idx); break end
                end
                pcall(function() dot:Destroy() end)
            end)
        end

        local function spawnStar(startProgress)
            if not alive or not starsLayer.Parent then return end
            if #activeStars >= 36 then return end

            local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
            local fromLeft = math.random(1, 2) == 1
            local startX = fromLeft and -200 or (vp.X + 200)
            local endX = fromLeft and (vp.X + 220) or -220
            local startY = math.random(-40, math.floor(vp.Y * 0.68))
            local endY = startY + math.random(140, 380)

            local prog = startProgress or 0
            local curX = startX + (endX - startX) * prog
            local curY = startY + (endY - startY) * prog

            local angle = math.deg(math.atan2(endY - startY, endX - startX))
            local depth = math.random(60, 115) / 100 -- depth scaling for realism
            local starSize = math.floor(18 * depth)
            local trailLen = math.floor(math.random(150, 260) * depth)
            local duration = (math.random(44, 78) / 10) * (1 - prog)
            if duration < 1.0 then duration = 1.0 end
            local hueOffset = math.random()
            local baseZ = zIndex or 0

            local holder = Instance.new("Frame")
            holder.Size = UDim2.new(0, trailLen + starSize + 16, 0, starSize + 18)
            holder.AnchorPoint = Vector2.new(0.92, 0.5)
            holder.Position = UDim2.fromOffset(curX, curY)
            holder.Rotation = angle
            holder.BackgroundTransparency = 1
            holder.ZIndex = baseZ
            holder.Parent = starsLayer

            local headOffsetX = -math.floor(starSize * 0.5 + 8)

            -- Layer 1: Wide atmospheric rainbow haze tail
            local outerGlow = Instance.new("Frame")
            outerGlow.Size = UDim2.new(0, trailLen, 0, math.max(8, math.floor(starSize * 0.42)))
            outerGlow.AnchorPoint = Vector2.new(1, 0.5)
            outerGlow.Position = UDim2.new(1, headOffsetX, 0.5, 0)
            outerGlow.BorderSizePixel = 0
            outerGlow.BackgroundColor3 = Color3.fromHSV(hueOffset, 0.85, 1)
            outerGlow.BackgroundTransparency = 1
            outerGlow.ZIndex = baseZ
            outerGlow.Parent = holder
            Instance.new("UICorner", outerGlow).CornerRadius = UDim.new(1, 0)
            local ogGrad = Instance.new("UIGradient")
            ogGrad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(0.35, 0.88),
                NumberSequenceKeypoint.new(0.75, 0.45),
                NumberSequenceKeypoint.new(1, 0),
            })
            ogGrad.Parent = outerGlow

            -- Layer 2: Focused mid glow tail
            local midGlow = Instance.new("Frame")
            midGlow.Size = UDim2.new(0, math.floor(trailLen * 0.82), 0, math.max(3, math.floor(starSize * 0.16)))
            midGlow.AnchorPoint = Vector2.new(1, 0.5)
            midGlow.Position = UDim2.new(1, headOffsetX, 0.5, 0)
            midGlow.BorderSizePixel = 0
            midGlow.BackgroundColor3 = Color3.fromHSV(hueOffset, 0.65, 1)
            midGlow.BackgroundTransparency = 1
            midGlow.ZIndex = baseZ + 1
            midGlow.Parent = holder
            Instance.new("UICorner", midGlow).CornerRadius = UDim.new(1, 0)
            local mgGrad = Instance.new("UIGradient")
            mgGrad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(0.45, 0.65),
                NumberSequenceKeypoint.new(0.85, 0.15),
                NumberSequenceKeypoint.new(1, 0),
            })
            mgGrad.Parent = midGlow

            -- Layer 3: Razor-thin white-hot inner streak
            local coreTrail = Instance.new("Frame")
            coreTrail.Size = UDim2.new(0, math.floor(trailLen * 0.58), 0, 1)
            coreTrail.AnchorPoint = Vector2.new(1, 0.5)
            coreTrail.Position = UDim2.new(1, headOffsetX, 0.5, 0)
            coreTrail.BorderSizePixel = 0
            coreTrail.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            coreTrail.BackgroundTransparency = 1
            coreTrail.ZIndex = baseZ + 2
            coreTrail.Parent = holder
            local ctGrad = Instance.new("UIGradient")
            ctGrad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(0.55, 0.35),
                NumberSequenceKeypoint.new(1, 0),
            })
            ctGrad.Parent = coreTrail

            -- Realistic star head with soft halo & tapered diffraction spikes
            local starHead = Instance.new("Frame")
            starHead.Size = UDim2.new(0, starSize * 2, 0, starSize * 2)
            starHead.AnchorPoint = Vector2.new(0.5, 0.5)
            starHead.Position = UDim2.new(1, headOffsetX, 0.5, 0)
            starHead.BackgroundTransparency = 1
            starHead.ZIndex = baseZ + 3
            starHead.Parent = holder

            local halo = Instance.new("Frame")
            local haloSz = math.floor(starSize * 1.15)
            halo.Size = UDim2.fromOffset(haloSz, haloSz)
            halo.AnchorPoint = Vector2.new(0.5, 0.5)
            halo.Position = UDim2.fromScale(0.5, 0.5)
            halo.BorderSizePixel = 0
            halo.BackgroundColor3 = Color3.fromHSV(hueOffset, 0.75, 1)
            halo.BackgroundTransparency = 1
            halo.ZIndex = baseZ + 2
            halo.Parent = starHead
            Instance.new("UICorner", halo).CornerRadius = UDim.new(1, 0)

            local spikes = {}
            local function addTaperedRay(len, thick, rot)
                local ray = Instance.new("Frame")
                ray.Size = UDim2.fromOffset(len, thick)
                ray.AnchorPoint = Vector2.new(0.5, 0.5)
                ray.Position = UDim2.fromScale(0.5, 0.5)
                ray.Rotation = rot
                ray.BorderSizePixel = 0
                ray.BackgroundColor3 = Color3.fromHSV(hueOffset, 0.45, 1)
                ray.BackgroundTransparency = 1
                ray.ZIndex = baseZ + 3
                ray.Parent = starHead
                local rGrad = Instance.new("UIGradient")
                rGrad.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.32, 0.55),
                    NumberSequenceKeypoint.new(0.5, 0),
                    NumberSequenceKeypoint.new(0.68, 0.55),
                    NumberSequenceKeypoint.new(1, 1),
                })
                rGrad.Parent = ray
                table.insert(spikes, ray)
            end

            addTaperedRay(math.floor(starSize * 1.75), 1, 0)
            addTaperedRay(math.floor(starSize * 1.75), 1, 90)
            addTaperedRay(math.floor(starSize * 0.95), 1, 45)
            addTaperedRay(math.floor(starSize * 0.95), 1, -45)

            local starCore = Instance.new("Frame")
            local coreSz = math.max(4, math.floor(starSize * 0.34))
            starCore.Size = UDim2.fromOffset(coreSz, coreSz)
            starCore.AnchorPoint = Vector2.new(0.5, 0.5)
            starCore.Position = UDim2.fromScale(0.5, 0.5)
            starCore.BorderSizePixel = 0
            starCore.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            starCore.BackgroundTransparency = 1
            starCore.ZIndex = baseZ + 4
            starCore.Parent = starHead
            Instance.new("UICorner", starCore).CornerRadius = UDim.new(1, 0)

            local entry = {
                holder = holder,
                outerGlow = outerGlow,
                midGlow = midGlow,
                coreTrail = coreTrail,
                halo = halo,
                starCore = starCore,
                spikes = spikes,
                hueOffset = hueOffset,
            }
            table.insert(activeStars, entry)

            local moveTween = TweenService:Create(holder, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
                Position = UDim2.fromOffset(endX, endY),
            })
            moveTween:Play()

            -- Smooth fade-in
            local fadeIn = 0.25
            TweenService:Create(outerGlow, TweenInfo.new(fadeIn), { BackgroundTransparency = 0.72 }):Play()
            TweenService:Create(midGlow, TweenInfo.new(fadeIn), { BackgroundTransparency = 0.32 }):Play()
            TweenService:Create(coreTrail, TweenInfo.new(fadeIn), { BackgroundTransparency = 0.08 }):Play()
            TweenService:Create(halo, TweenInfo.new(fadeIn), { BackgroundTransparency = 0.68 }):Play()
            TweenService:Create(starCore, TweenInfo.new(fadeIn), { BackgroundTransparency = 0.02 }):Play()
            for _, sp in ipairs(spikes) do
                TweenService:Create(sp, TweenInfo.new(fadeIn), { BackgroundTransparency = 0.1 }):Play()
            end

            -- Smooth fade-out
            task.delay(duration * 0.68, function()
                local fadeOut = duration * 0.32
                if outerGlow.Parent then TweenService:Create(outerGlow, TweenInfo.new(fadeOut), { BackgroundTransparency = 1 }):Play() end
                if midGlow.Parent then TweenService:Create(midGlow, TweenInfo.new(fadeOut), { BackgroundTransparency = 1 }):Play() end
                if coreTrail.Parent then TweenService:Create(coreTrail, TweenInfo.new(fadeOut), { BackgroundTransparency = 1 }):Play() end
                if halo.Parent then TweenService:Create(halo, TweenInfo.new(fadeOut), { BackgroundTransparency = 1 }):Play() end
                if starCore.Parent then TweenService:Create(starCore, TweenInfo.new(fadeOut), { BackgroundTransparency = 1 }):Play() end
                for _, sp in ipairs(spikes) do
                    if sp.Parent then TweenService:Create(sp, TweenInfo.new(fadeOut), { BackgroundTransparency = 1 }):Play() end
                end
            end)

            task.delay(duration + 0.05, function()
                for idx, item in ipairs(activeStars) do
                    if item == entry then
                        table.remove(activeStars, idx)
                        break
                    end
                end
                pcall(function() holder:Destroy() end)
            end)
        end

        local conn
        conn = RunService.RenderStepped:Connect(function()
            if not starsLayer.Parent then
                alive = false
                if conn then conn:Disconnect() end
                return
            end

            local active = (isActiveFn == nil) or (isActiveFn() == true)
            starsLayer.Visible = active
            if not active then
                burstDone = false
                return
            end

            local t = tick()
            if not burstDone then
                burstDone = true
                task.spawn(function()
                    for i = 1, 5 do
                        if not alive or not starsLayer.Parent then break end
                        spawnStar(math.random(10, 65) / 100)
                        spawnTwinkle()
                        task.wait(0.06)
                    end
                end)
                lastSpawn = t
                lastTwinkle = t
            end

            if (t - lastSpawn) >= nextInterval then
                lastSpawn = t
                nextInterval = math.random(14, 30) / 100
                spawnStar(0)
            end

            if (t - lastTwinkle) >= 0.32 then
                lastTwinkle = t
                spawnTwinkle()
            end

            for _, s in ipairs(activeStars) do
                local c = Color3.fromHSV((t * 0.24 + s.hueOffset) % 1, 0.88, 1)
                local softC = Color3.fromHSV((t * 0.24 + s.hueOffset) % 1, 0.45, 1)
                if s.outerGlow and s.outerGlow.Parent then s.outerGlow.BackgroundColor3 = c end
                if s.midGlow and s.midGlow.Parent then s.midGlow.BackgroundColor3 = softC end
                if s.halo and s.halo.Parent then s.halo.BackgroundColor3 = c end
                for _, sp in ipairs(s.spikes) do
                    if sp.Parent then sp.BackgroundColor3 = softC end
                end
            end
        end)

        starsLayer.Destroying:Connect(function()
            alive = false
            if conn then conn:Disconnect() end
        end)

        return conn, starsLayer
    end

    local function PromptMelancholyUniversalMenu()
        local parent = getSafeUIParent()
        if not parent then return true end

        local KEY_FILE = "melancholy_saved_key.txt"
        local KEY_META_FILE = "melancholy_key_time.txt"
        local KEY_DEFS = {
            admin = { label = "ADMIN (LIFETIME)", lifetime = true, duration = nil },
        }

        local savedKey = ""
        local savedActivatedAt = nil
        pcall(function()
            if type(isfile) == "function" and type(readfile) == "function" then
                if isfile(KEY_FILE) then
                    savedKey = string.gsub(readfile(KEY_FILE) or "", "^%s*(.-)%s*$", "%1")
                end
                if isfile(KEY_META_FILE) then
                    local raw = readfile(KEY_META_FILE) or ""
                    local storedKey, storedTs = string.match(raw, "^([^|]+)|(%d+)$")
                    if storedKey and storedTs and string.lower(storedKey) == string.lower(savedKey) then
                        savedActivatedAt = tonumber(storedTs)
                    end
                end
            end
        end)

        local function formatDuration(secs)
            if secs <= 0 then return "Expired" end
            local d = math.floor(secs / 86400)
            local h = math.floor((secs % 86400) / 3600)
            local m = math.floor((secs % 3600) / 60)
            local s = math.floor(secs % 60)
            if d > 0 then
                return string.format("%dd %02dh %02dm %02ds", d, h, m, s)
            end
            return string.format("%02dh %02dm %02ds", h, m, s)
        end

        local function persistKeyMeta(k, ts)
            pcall(function()
                if type(writefile) == "function" then
                    writefile(KEY_FILE, k)
                    if ts then
                        writefile(KEY_META_FILE, string.lower(k) .. "|" .. tostring(math.floor(ts)))
                    else
                        writefile(KEY_META_FILE, "")
                    end
                end
            end)
        end

        local function getKeyInfo(k)
            local cleaned = string.lower(string.gsub(k or "", "^%s*(.-)%s*$", "%1"))
            local def = KEY_DEFS[cleaned]
            if not def then
                return {
                    valid = false,
                    expired = false,
                    lifetime = false,
                    label = "NONE",
                    remainingText = "No valid key",
                }
            end
            if def.lifetime then
                return {
                    valid = true,
                    expired = false,
                    lifetime = true,
                    label = def.label,
                    remainingText = "Lifetime",
                }
            end
            local started = savedActivatedAt
            if not started then
                started = os.time()
                savedActivatedAt = started
                persistKeyMeta(cleaned, started)
            end
            local rem = def.duration - (os.time() - started)
            if rem <= 0 then
                return {
                    valid = false,
                    expired = true,
                    lifetime = false,
                    label = def.label,
                    remainingText = "Expired",
                }
            end
            return {
                valid = true,
                expired = false,
                lifetime = false,
                label = def.label,
                remainingText = formatDuration(rem),
            }
        end

        local currentInfo = getKeyInfo(savedKey)
        local keyVerified = currentInfo.valid

        -- Street Life Remastered / Linoria Palette
        local C_BG      = Color3.fromRGB(20, 20, 20)
        local C_MAIN    = Color3.fromRGB(28, 28, 28)
        local C_DARK    = Color3.fromRGB(16, 16, 16)
        local C_OUTLINE = Color3.fromRGB(50, 50, 50)
        local C_ACCENT  = Color3.fromRGB(0, 85, 255)
        local C_FONT    = Color3.fromRGB(255, 255, 255)
        local C_MUTED   = Color3.fromRGB(165, 165, 175)
        local C_GREEN   = Color3.fromRGB(70, 235, 130)
        local C_RED     = Color3.fromRGB(255, 75, 75)
        local C_YELLOW  = Color3.fromRGB(255, 195, 75)
        local FONT      = Enum.Font.Code

        local loaderGui = Instance.new("ScreenGui")
        loaderGui.Name = "Melancholy_UniversalMenu"
        loaderGui.ResetOnSpawn = false
        loaderGui.DisplayOrder = 1000000
        loaderGui.IgnoreGuiInset = true
        pcall(function()
            if typeof(protectgui) == "function" then
                protectgui(loaderGui)
            elseif typeof(protect_gui) == "function" then
                protect_gui(loaderGui)
            elseif syn and syn.protect_gui then
                syn.protect_gui(loaderGui)
            end
        end)
        loaderGui.Parent = parent

        local bg = Instance.new("TextButton")
        bg.Size = UDim2.new(1, 0, 1, 0)
        bg.BackgroundColor3 = Color3.new(0, 0, 0)
        bg.BackgroundTransparency = 0.28
        bg.BorderSizePixel = 0
        bg.Text = ""
        bg.AutoButtonColor = false
        bg.Modal = true
        bg.Parent = loaderGui

        local loaderOpen = true
        local loaderMinimized = false
        local starsConn = CreateRainbowStarsController(bg, function()
            return loaderOpen and not loaderMinimized
        end, 2)

        -- Bigger Linoria-styled Outer Window (860 x 560)
        local outer = Instance.new("Frame")
        outer.Size = UDim2.new(0, 860, 0, 560)
        outer.AnchorPoint = Vector2.new(0.5, 0.5)
        outer.Position = UDim2.new(0.5, 0, 0.5, 0)
        outer.BackgroundColor3 = Color3.new(0, 0, 0)
        outer.BorderSizePixel = 0
        outer.ZIndex = 5
        outer.Parent = bg

        -- Multi-layered feathered drop shadow behind Universal Menu
        local shadowLayers = {
            { pad = 8,  trans = 0.42 },
            { pad = 16, trans = 0.62 },
            { pad = 26, trans = 0.78 },
            { pad = 38, trans = 0.89 },
        }
        for _, sl in ipairs(shadowLayers) do
            local sh = Instance.new("Frame")
            sh.Size = UDim2.new(1, sl.pad * 2, 1, sl.pad * 2)
            sh.Position = UDim2.new(0, -sl.pad, 0, -sl.pad + 3)
            sh.BackgroundColor3 = Color3.new(0, 0, 0)
            sh.BackgroundTransparency = sl.trans
            sh.BorderSizePixel = 0
            sh.ZIndex = 4
            sh.Parent = outer
        end

        -- Draggable from anywhere on the menu using UDim2 delta (zero jump)
        outer.Active = true
        local draggingMenu = false
        local dragStartMouse = nil
        local dragStartPos = nil

        outer.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 then
                draggingMenu = true
                dragStartMouse = UserInputService:GetMouseLocation()
                dragStartPos = outer.Position
            end
        end)

        local dragEndConn = UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 then
                draggingMenu = false
            end
        end)

        -- Reopen Box (shown when X is clicked; destroyed once a script is loaded)
        local reopenBox = Instance.new("TextButton")
        reopenBox.Name = "Melancholy_ReopenBox"
        reopenBox.Size = UDim2.new(0, 44, 0, 44)
        reopenBox.AnchorPoint = Vector2.new(0, 0.5)
        reopenBox.Position = UDim2.new(0, 18, 0.5, 0)
        reopenBox.BackgroundColor3 = C_BG
        reopenBox.BorderColor3 = C_ACCENT
        reopenBox.BorderSizePixel = 1
        reopenBox.AutoButtonColor = true
        reopenBox.Font = FONT
        reopenBox.TextSize = 16
        reopenBox.TextColor3 = C_FONT
        reopenBox.Text = "M"
        reopenBox.Visible = false
        reopenBox.ZIndex = 20
        reopenBox.Parent = loaderGui

        local reopenTop = Instance.new("Frame")
        reopenTop.Size = UDim2.new(1, 0, 0, 2)
        reopenTop.BackgroundColor3 = C_ACCENT
        reopenTop.BorderSizePixel = 0
        reopenTop.ZIndex = 21
        reopenTop.Parent = reopenBox

        local inner = Instance.new("Frame")
        inner.Size = UDim2.new(1, -2, 1, -2)
        inner.Position = UDim2.new(0, 1, 0, 1)
        inner.BackgroundColor3 = C_MAIN
        inner.BorderColor3 = C_ACCENT
        inner.BorderMode = Enum.BorderMode.Inset
        inner.BorderSizePixel = 1
        inner.ZIndex = 5
        inner.Parent = outer

        -- Title bar (matches Street Life Remastered Linoria header)
        local titleLeft = Instance.new("TextLabel")
        titleLeft.Size = UDim2.new(0, 180, 0, 26)
        titleLeft.Position = UDim2.new(0, 10, 0, 0)
        titleLeft.BackgroundTransparency = 1
        titleLeft.Font = FONT
        titleLeft.TextSize = 14
        titleLeft.TextColor3 = C_FONT
        titleLeft.TextStrokeTransparency = 0.4
        titleLeft.Text = "Melancholy"
        titleLeft.TextXAlignment = Enum.TextXAlignment.Left
        titleLeft.ZIndex = 7
        titleLeft.Parent = inner

        local titleCenter = Instance.new("TextLabel")
        titleCenter.Size = UDim2.new(1, -360, 0, 26)
        titleCenter.Position = UDim2.new(0, 180, 0, 0)
        titleCenter.BackgroundTransparency = 1
        titleCenter.Font = FONT
        titleCenter.TextSize = 13
        titleCenter.TextColor3 = C_MUTED
        titleCenter.TextStrokeTransparency = 0.5
        local actualPlaceName = GameName
        if not actualPlaceName or actualPlaceName == "" then
            pcall(function()
                if game.PlaceId and game.PlaceId > 0 then
                    local info = MarketplaceService:GetProductInfo(game.PlaceId)
                    if info and type(info.Name) == "string" and #info.Name > 0 then
                        actualPlaceName = info.Name
                        GameName = info.Name
                    end
                end
            end)
        end
        local displayPlace = actualPlaceName or ((game.PlaceId and game.PlaceId > 0) and ("Place #" .. tostring(game.PlaceId)) or "Unknown Game")
        titleCenter.Text = "Universal Loader  |  " .. displayPlace
        titleCenter.TextXAlignment = Enum.TextXAlignment.Center
        titleCenter.ZIndex = 7
        titleCenter.Parent = inner

        local closeBtn = Instance.new("TextButton")
        closeBtn.Size = UDim2.new(0, 22, 0, 18)
        closeBtn.Position = UDim2.new(1, -28, 0, 4)
        closeBtn.BackgroundColor3 = C_BG
        closeBtn.BorderColor3 = C_OUTLINE
        closeBtn.BorderSizePixel = 1
        closeBtn.Font = FONT
        closeBtn.TextSize = 12
        closeBtn.TextColor3 = C_FONT
        closeBtn.Text = "X"
        closeBtn.ZIndex = 8
        closeBtn.Parent = inner

        -- MainSectionOuter (Linoria dark inner container)
        local mainOuter = Instance.new("Frame")
        mainOuter.Size = UDim2.new(1, -16, 1, -34)
        mainOuter.Position = UDim2.new(0, 8, 0, 26)
        mainOuter.BackgroundColor3 = C_BG
        mainOuter.BorderColor3 = C_OUTLINE
        mainOuter.BorderSizePixel = 1
        mainOuter.ZIndex = 6
        mainOuter.Parent = inner

        local mainInner = Instance.new("Frame")
        mainInner.Size = UDim2.new(1, -2, 1, -2)
        mainInner.Position = UDim2.new(0, 1, 0, 1)
        mainInner.BackgroundColor3 = C_BG
        mainInner.BorderColor3 = Color3.new(0, 0, 0)
        mainInner.BorderSizePixel = 1
        mainInner.ZIndex = 6
        mainInner.Parent = mainOuter

        -- Top Tab Bar (exact Linoria flat tab strip)
        local tabArea = Instance.new("Frame")
        tabArea.Size = UDim2.new(1, -16, 0, 24)
        tabArea.Position = UDim2.new(0, 8, 0, 8)
        tabArea.BackgroundTransparency = 1
        tabArea.ZIndex = 7
        tabArea.Parent = mainInner

        local tabLayout = Instance.new("UIListLayout")
        tabLayout.FillDirection = Enum.FillDirection.Horizontal
        tabLayout.Padding = UDim.new(0, 6)
        tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
        tabLayout.Parent = tabArea

        local container = Instance.new("Frame")
        container.Size = UDim2.new(1, -16, 1, -40)
        container.Position = UDim2.new(0, 8, 0, 32)
        container.BackgroundColor3 = C_MAIN
        container.BorderColor3 = C_OUTLINE
        container.BorderSizePixel = 1
        container.ZIndex = 6
        container.Parent = mainInner

        local function createGroupbox(parentPage, titleText, pos, size)
            local box = Instance.new("Frame")
            box.Position = pos
            box.Size = size
            box.BackgroundColor3 = C_BG
            box.BorderColor3 = C_OUTLINE
            box.BorderSizePixel = 1
            box.ZIndex = 7
            box.Parent = parentPage

            local topAccent = Instance.new("Frame")
            topAccent.Size = UDim2.new(1, 0, 0, 2)
            topAccent.BackgroundColor3 = C_ACCENT
            topAccent.BorderSizePixel = 0
            topAccent.ZIndex = 8
            topAccent.Parent = box

            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -16, 0, 20)
            lbl.Position = UDim2.new(0, 8, 0, 4)
            lbl.BackgroundTransparency = 1
            lbl.Font = FONT
            lbl.TextSize = 13
            lbl.TextColor3 = C_FONT
            lbl.TextStrokeTransparency = 0.5
            lbl.Text = titleText
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.ZIndex = 8
            lbl.Parent = box

            local sep = Instance.new("Frame")
            sep.Size = UDim2.new(1, -16, 0, 1)
            sep.Position = UDim2.new(0, 8, 0, 24)
            sep.BackgroundColor3 = C_OUTLINE
            sep.BorderSizePixel = 0
            sep.ZIndex = 8
            sep.Parent = box

            return box
        end

        -- Content Pages
        local gamesPage = Instance.new("Frame")
        gamesPage.Size = UDim2.new(1, -16, 1, -16)
        gamesPage.Position = UDim2.new(0, 8, 0, 8)
        gamesPage.BackgroundTransparency = 1
        gamesPage.ZIndex = 6
        gamesPage.Parent = container

        local settingsPage = Instance.new("Frame")
        settingsPage.Size = UDim2.new(1, -16, 1, -16)
        settingsPage.Position = UDim2.new(0, 8, 0, 8)
        settingsPage.BackgroundTransparency = 1
        settingsPage.Visible = false
        settingsPage.ZIndex = 6
        settingsPage.Parent = container

        local creditsPage = Instance.new("Frame")
        creditsPage.Size = UDim2.new(1, -16, 1, -16)
        creditsPage.Position = UDim2.new(0, 8, 0, 8)
        creditsPage.BackgroundTransparency = 1
        creditsPage.Visible = false
        creditsPage.ZIndex = 6
        creditsPage.Parent = container

        local navButtons = {}
        local function switchTab(tabName)
            gamesPage.Visible = (tabName == "Games")
            settingsPage.Visible = (tabName == "Settings")
            creditsPage.Visible = (tabName == "Credits")
            for _, item in ipairs(navButtons) do
                local active = (item.name == tabName)
                item.btn.BackgroundColor3 = active and C_MAIN or C_BG
                item.btn.TextColor3 = active and C_FONT or C_MUTED
                item.accent.Visible = active
            end
        end

        for idx, tName in ipairs({ "Games", "Settings", "Credits" }) do
            local tb = Instance.new("TextButton")
            tb.Size = UDim2.new(0, 110, 1, 0)
            tb.BackgroundColor3 = C_BG
            tb.BorderColor3 = C_OUTLINE
            tb.BorderSizePixel = 1
            tb.AutoButtonColor = false
            tb.Font = FONT
            tb.TextSize = 13
            tb.Text = tName
            tb.LayoutOrder = idx
            tb.ZIndex = 8
            tb.Parent = tabArea

            local topLine = Instance.new("Frame")
            topLine.Size = UDim2.new(1, 0, 0, 2)
            topLine.BackgroundColor3 = C_ACCENT
            topLine.BorderSizePixel = 0
            topLine.Visible = false
            topLine.ZIndex = 9
            topLine.Parent = tb

            table.insert(navButtons, { name = tName, btn = tb, accent = topLine })
            tb.MouseButton1Click:Connect(function()
                switchTab(tName)
            end)
        end

        -- ==================== GAMES TAB ====================
        local GAME_STATUSES = {
            Undetected = { text = "UNDETECTED", color = C_GREEN },
            Detected   = { text = "DETECTED",   color = C_RED },
            Down       = { text = "DOWN",       color = C_YELLOW },
            Soon       = { text = "SOON",       color = C_MUTED },
        }

        local games = {
            {
                id = "street_life",
                name = "Street Life Remastered",
                placeId = 71600459831333,
                universeId = 6726637224,
                scriptUpdated = "2026-12-26",
                keywords = { "street life" },
                status = "Undetected",
                tagline = "Combat | ESP | Gun Mods",
                description = "Loads the complete Melancholy Street Life Remastered script:\n\n• Silent Aim & Aimlock with FOV circles\n• Player & Crate ESP\n• Skeleton, Health Bar & Inventory Viewer\n• Gun Chams, Bullet Tracers & Rapid Fire\n• Freecam, World Visuals & Storm Intro\n\nEnter and save a valid key in the Settings tab to execute.",
                available = true,
            },
            {
                id = "project_intercept",
                name = "Project Intercept",
                placeId = 104009400342433,
                universeId = 10773183245,
                scriptUpdated = "2026-12-26",
                keywords = { "project intercept", "intercept" },
                status = "Undetected",
                tagline = "Autofarm | Build | Visuals",
                description = "Loads the Melancholy Project Intercept script:\n\n• Main: Autofarm (Auto Craft, Auto Sell, Auto Load, Auto Buy Defense Rockets, Auto Launch, Auto Fire, Auto Research, Auto Claim Quests) & Config (Craft Rocket, Target)\n• Build: Select Source, Place Build, File Name, Save Build, Buy Missing Material, Assemble Missing Material, Pick Up All\n• Visuals: Fullbright, Remove Fog, No Shadows, Remove Blur & Glare, Remove Grass & Custom Time\n\nEnter and save a valid key in the Settings tab to execute.",
                available = true,
            },
            {
                id = "breakout",
                name = "Breakout",
                placeId = 97152383715688,
                universeId = 10787456017,
                scriptUpdated = "2026-12-26",
                keywords = { "breakout" },
                status = "Undetected",
                tagline = "Combat | Visuals | Information",
                description = "Loads the Melancholy Breakout script:\n\n• Combat: Silent Aim, FOV Circle, Aimlock & Wallbang\n• Visuals: Player ESP (Boxes, Names, Distance, Health, Tracers, Chams, Skeleton, Head Dot, Look Ray, Avatar, Inventory) & World Visuals (Fullbright, Remove Fog, No Shadows, Remove Blur & Glare, Remove Grass, Custom Time & Ambient)\n• Settings: Menu, Information, Themes & Configs\n\nEnter and save a valid key in the Settings tab to execute.",
                available = true,
            },
            {
                id = "universal",
                name = "Universal Hub",
                keywords = { "universal" },
                status = "Soon",
                tagline = "Generic Aimbot & ESP",
                description = "Universal fallback module for any Roblox experience is currently in development.\n\nSelect Street Life Remastered to execute now.",
                available = false,
            },
            {
                id = "da_hood",
                name = "Da Hood",
                keywords = { "da hood" },
                status = "Soon",
                tagline = "Lock & Visuals Module",
                description = "Dedicated Da Hood module is currently in development.\n\nSelect Street Life Remastered to execute now.",
                available = false,
            },
            {
                id = "criminality",
                name = "Criminality",
                keywords = { "criminality" },
                status = "Soon",
                tagline = "ESP & Safe/Dealer Tracker",
                description = "Dedicated Criminality module is currently in development.\n\nSelect Street Life Remastered to execute now.",
                available = false,
            },
        }

        for _, g in ipairs(games) do
            local st = GAME_STATUSES[g.status] or GAME_STATUSES.Soon
            g.tag = st.text
            g.tagColor = st.color
            g.liveName = g.name
            g.gameUpdated = g.placeId and "Fetching..." or "N/A"
            if g.placeId then
                task.spawn(function()
                    pcall(function()
                        local info = MarketplaceService:GetProductInfo(g.placeId)
                        if info then
                            if type(info.Name) == "string" and #info.Name > 0 then
                                g.liveName = info.Name
                            end
                            if type(info.Updated) == "string" and #info.Updated >= 10 then
                                g.gameUpdated = string.sub(info.Updated, 1, 10)
                            else
                                g.gameUpdated = "Unknown"
                            end
                        end
                    end)
                end)
            end
        end

        local listBox = createGroupbox(gamesPage, "Supported Games", UDim2.new(0, 0, 0, 0), UDim2.new(0, 310, 1, 0))

        -- Auto-detect current game banner (match PlaceId / GameId first, then keyword)
        local lowerPlaceName = string.lower(tostring(actualPlaceName or ""))
        local detectedGame = nil
        for _, g in ipairs(games) do
            if (g.placeId and game.PlaceId == g.placeId) or (g.universeId and game.GameId == g.universeId) then
                detectedGame = g
                break
            end
        end
        if not detectedGame and lowerPlaceName ~= "" then
            for _, g in ipairs(games) do
                for _, kw in ipairs(g.keywords or {}) do
                    if string.find(lowerPlaceName, kw, 1, true) then
                        detectedGame = g
                        break
                    end
                end
                if detectedGame then break end
            end
        end

        local detectBanner = Instance.new("TextLabel")
        detectBanner.Size = UDim2.new(1, -16, 0, 32)
        detectBanner.Position = UDim2.new(0, 8, 0, 30)
        detectBanner.BackgroundColor3 = C_DARK
        detectBanner.BorderColor3 = detectedGame and C_GREEN or C_YELLOW
        detectBanner.BorderSizePixel = 1
        detectBanner.Font = FONT
        detectBanner.TextSize = 11
        detectBanner.TextWrapped = true
        detectBanner.TextXAlignment = Enum.TextXAlignment.Left
        detectBanner.ZIndex = 8
        detectBanner.Parent = listBox
        local dbPad = Instance.new("UIPadding"); dbPad.PaddingLeft = UDim.new(0, 8); dbPad.PaddingRight = UDim.new(0, 8); dbPad.Parent = detectBanner

        if detectedGame then
            detectBanner.Text = "Detected: " .. detectedGame.name
            detectBanner.TextColor3 = C_GREEN
        else
            detectBanner.Text = "No script for this game — request in the Discord"
            detectBanner.TextColor3 = C_YELLOW
        end

        local searchBox = Instance.new("TextBox")
        searchBox.Size = UDim2.new(1, -16, 0, 26)
        searchBox.Position = UDim2.new(0, 8, 0, 68)
        searchBox.BackgroundColor3 = C_DARK
        searchBox.BorderColor3 = C_OUTLINE
        searchBox.BorderSizePixel = 1
        searchBox.Font = FONT
        searchBox.TextSize = 12
        searchBox.TextColor3 = C_FONT
        searchBox.PlaceholderText = "Search games..."
        searchBox.PlaceholderColor3 = Color3.fromRGB(115, 115, 125)
        searchBox.Text = ""
        searchBox.ClearTextOnFocus = false
        searchBox.ZIndex = 8
        searchBox.Parent = listBox
        local sbPad = Instance.new("UIPadding"); sbPad.PaddingLeft = UDim.new(0, 8); sbPad.Parent = searchBox

        local listFrame = Instance.new("ScrollingFrame")
        listFrame.Size = UDim2.new(1, -16, 1, -108)
        listFrame.Position = UDim2.new(0, 8, 0, 100)
        listFrame.BackgroundTransparency = 1
        listFrame.BorderSizePixel = 0
        listFrame.ScrollBarThickness = 2
        listFrame.ScrollBarImageColor3 = C_ACCENT
        listFrame.CanvasSize = UDim2.new(0, 0, 0, #games * 64 + 8)
        listFrame.ZIndex = 8
        listFrame.Parent = listBox

        local listLayout = Instance.new("UIListLayout")
        listLayout.Padding = UDim.new(0, 6)
        listLayout.SortOrder = Enum.SortOrder.LayoutOrder
        listLayout.Parent = listFrame

        local noMatchLbl = Instance.new("TextLabel")
        noMatchLbl.Size = UDim2.new(1, -16, 0, 36)
        noMatchLbl.Position = UDim2.new(0, 8, 0, 104)
        noMatchLbl.BackgroundTransparency = 1
        noMatchLbl.Font = FONT
        noMatchLbl.TextSize = 12
        noMatchLbl.TextColor3 = C_MUTED
        noMatchLbl.Text = "No matching scripts found."
        noMatchLbl.Visible = false
        noMatchLbl.ZIndex = 8
        noMatchLbl.Parent = listBox

        local detailBox = createGroupbox(gamesPage, "Script Details", UDim2.new(0, 322, 0, 0), UDim2.new(1, -322, 1, 0))

        -- Game Profile Card (icon + live title + game/script update dates)
        local profileFrame = Instance.new("Frame")
        profileFrame.Size = UDim2.new(1, -24, 0, 72)
        profileFrame.Position = UDim2.new(0, 12, 0, 32)
        profileFrame.BackgroundColor3 = C_DARK
        profileFrame.BorderColor3 = C_OUTLINE
        profileFrame.BorderSizePixel = 1
        profileFrame.ZIndex = 8
        profileFrame.Parent = detailBox

        local gameThumb = Instance.new("ImageLabel")
        gameThumb.Size = UDim2.new(0, 60, 0, 60)
        gameThumb.Position = UDim2.new(0, 6, 0, 6)
        gameThumb.BackgroundColor3 = C_BG
        gameThumb.BorderColor3 = C_OUTLINE
        gameThumb.BorderSizePixel = 1
        gameThumb.ScaleType = Enum.ScaleType.Crop
        gameThumb.Image = ""
        gameThumb.ZIndex = 9
        gameThumb.Parent = profileFrame

        local detailTitle = Instance.new("TextLabel")
        detailTitle.Size = UDim2.new(1, -80, 0, 22)
        detailTitle.Position = UDim2.new(0, 74, 0, 6)
        detailTitle.BackgroundTransparency = 1
        detailTitle.Font = FONT
        detailTitle.TextSize = 15
        detailTitle.TextColor3 = C_FONT
        detailTitle.TextStrokeTransparency = 0.4
        detailTitle.TextXAlignment = Enum.TextXAlignment.Left
        detailTitle.TextTruncate = Enum.TextTruncate.AtEnd
        detailTitle.ZIndex = 9
        detailTitle.Parent = profileFrame

        local gameUpdateLbl = Instance.new("TextLabel")
        gameUpdateLbl.Size = UDim2.new(1, -80, 0, 18)
        gameUpdateLbl.Position = UDim2.new(0, 74, 0, 29)
        gameUpdateLbl.BackgroundTransparency = 1
        gameUpdateLbl.Font = FONT
        gameUpdateLbl.TextSize = 11
        gameUpdateLbl.TextColor3 = C_MUTED
        gameUpdateLbl.TextXAlignment = Enum.TextXAlignment.Left
        gameUpdateLbl.TextTruncate = Enum.TextTruncate.AtEnd
        gameUpdateLbl.ZIndex = 9
        gameUpdateLbl.Parent = profileFrame

        local scriptUpdateLbl = Instance.new("TextLabel")
        scriptUpdateLbl.Size = UDim2.new(1, -80, 0, 18)
        scriptUpdateLbl.Position = UDim2.new(0, 74, 0, 48)
        scriptUpdateLbl.BackgroundTransparency = 1
        scriptUpdateLbl.Font = FONT
        scriptUpdateLbl.TextSize = 11
        scriptUpdateLbl.TextColor3 = C_ACCENT
        scriptUpdateLbl.TextXAlignment = Enum.TextXAlignment.Left
        scriptUpdateLbl.TextTruncate = Enum.TextTruncate.AtEnd
        scriptUpdateLbl.ZIndex = 9
        scriptUpdateLbl.Parent = profileFrame

        local detailTag = Instance.new("TextLabel")
        detailTag.Size = UDim2.new(0, 175, 0, 22)
        detailTag.Position = UDim2.new(0, 12, 0, 112)
        detailTag.BackgroundColor3 = C_DARK
        detailTag.BorderColor3 = C_OUTLINE
        detailTag.BorderSizePixel = 1
        detailTag.Font = FONT
        detailTag.TextSize = 11
        detailTag.ZIndex = 8
        detailTag.Parent = detailBox

        local keyBadge = Instance.new("TextLabel")
        keyBadge.Size = UDim2.new(1, -205, 0, 22)
        keyBadge.Position = UDim2.new(0, 193, 0, 112)
        keyBadge.BackgroundColor3 = C_DARK
        keyBadge.BorderColor3 = C_OUTLINE
        keyBadge.BorderSizePixel = 1
        keyBadge.Font = FONT
        keyBadge.TextSize = 11
        keyBadge.ZIndex = 8
        keyBadge.Parent = detailBox

        local detailDesc = Instance.new("TextLabel")
        detailDesc.Size = UDim2.new(1, -24, 1, -246)
        detailDesc.Position = UDim2.new(0, 12, 0, 142)
        detailDesc.BackgroundColor3 = C_DARK
        detailDesc.BorderColor3 = C_OUTLINE
        detailDesc.BorderSizePixel = 1
        detailDesc.Font = FONT
        detailDesc.TextSize = 13
        detailDesc.TextWrapped = true
        detailDesc.TextYAlignment = Enum.TextYAlignment.Top
        detailDesc.TextXAlignment = Enum.TextXAlignment.Left
        detailDesc.TextColor3 = Color3.fromRGB(210, 210, 220)
        detailDesc.ZIndex = 8
        detailDesc.Parent = detailBox

        local descPad = Instance.new("UIPadding")
        descPad.PaddingTop = UDim.new(0, 10)
        descPad.PaddingLeft = UDim.new(0, 10)
        descPad.PaddingRight = UDim.new(0, 10)
        descPad.PaddingBottom = UDim.new(0, 10)
        descPad.Parent = detailDesc

        local keyDurBar = Instance.new("TextLabel")
        keyDurBar.Size = UDim2.new(1, -24, 0, 26)
        keyDurBar.Position = UDim2.new(0, 12, 1, -96)
        keyDurBar.BackgroundColor3 = C_DARK
        keyDurBar.BorderColor3 = C_OUTLINE
        keyDurBar.BorderSizePixel = 1
        keyDurBar.Font = FONT
        keyDurBar.TextSize = 12
        keyDurBar.TextColor3 = C_MUTED
        keyDurBar.TextXAlignment = Enum.TextXAlignment.Left
        keyDurBar.ZIndex = 8
        keyDurBar.Parent = detailBox

        local durPad = Instance.new("UIPadding")
        durPad.PaddingLeft = UDim.new(0, 8)
        durPad.Parent = keyDurBar

        local statusLbl = Instance.new("TextLabel")
        statusLbl.Size = UDim2.new(1, -24, 0, 18)
        statusLbl.Position = UDim2.new(0, 12, 1, -66)
        statusLbl.BackgroundTransparency = 1
        statusLbl.Font = FONT
        statusLbl.TextSize = 12
        statusLbl.TextColor3 = C_RED
        statusLbl.Text = ""
        statusLbl.TextXAlignment = Enum.TextXAlignment.Left
        statusLbl.ZIndex = 8
        statusLbl.Parent = detailBox

        local execBtn = Instance.new("TextButton")
        execBtn.Size = UDim2.new(1, -24, 0, 36)
        execBtn.Position = UDim2.new(0, 12, 1, -46)
        execBtn.BackgroundColor3 = C_MAIN
        execBtn.BorderColor3 = C_ACCENT
        execBtn.BorderSizePixel = 1
        execBtn.AutoButtonColor = true
        execBtn.Font = FONT
        execBtn.TextSize = 13
        execBtn.TextColor3 = C_FONT
        execBtn.TextStrokeTransparency = 0.5
        execBtn.Text = "Execute Script"
        execBtn.ZIndex = 8
        execBtn.Parent = detailBox

        -- ==================== SETTINGS TAB (KEY SYSTEM & DURATION) ====================
        local keyBoxGroup = createGroupbox(settingsPage, "Key Authentication", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, 220))

        local sSub = Instance.new("TextLabel")
        sSub.Size = UDim2.new(1, -24, 0, 20)
        sSub.Position = UDim2.new(0, 12, 0, 34)
        sSub.BackgroundTransparency = 1
        sSub.Font = FONT
        sSub.TextSize = 12
        sSub.TextColor3 = C_MUTED
        sSub.Text = "Enter your key below and click Save Key to unlock execution. Saved keys persist automatically."
        sSub.TextXAlignment = Enum.TextXAlignment.Left
        sSub.ZIndex = 8
        sSub.Parent = keyBoxGroup

        local keyBox = Instance.new("TextBox")
        keyBox.Size = UDim2.new(1, -24, 0, 36)
        keyBox.Position = UDim2.new(0, 12, 0, 62)
        keyBox.BackgroundColor3 = C_DARK
        keyBox.BorderColor3 = C_OUTLINE
        keyBox.BorderSizePixel = 1
        keyBox.Font = FONT
        keyBox.TextSize = 14
        keyBox.TextColor3 = C_FONT
        keyBox.PlaceholderText = "Enter key..."
        keyBox.PlaceholderColor3 = Color3.fromRGB(115, 115, 125)
        keyBox.Text = savedKey
        keyBox.ClearTextOnFocus = false
        keyBox.ZIndex = 8
        keyBox.Parent = keyBoxGroup

        local saveKeyBtn = Instance.new("TextButton")
        saveKeyBtn.Size = UDim2.new(0, 190, 0, 32)
        saveKeyBtn.Position = UDim2.new(0, 12, 0, 108)
        saveKeyBtn.BackgroundColor3 = C_MAIN
        saveKeyBtn.BorderColor3 = C_ACCENT
        saveKeyBtn.BorderSizePixel = 1
        saveKeyBtn.Font = FONT
        saveKeyBtn.TextSize = 13
        saveKeyBtn.TextColor3 = C_FONT
        saveKeyBtn.Text = "Save Key"
        saveKeyBtn.ZIndex = 8
        saveKeyBtn.Parent = keyBoxGroup

        local clearKeyBtn = Instance.new("TextButton")
        clearKeyBtn.Size = UDim2.new(0, 130, 0, 32)
        clearKeyBtn.Position = UDim2.new(0, 210, 0, 108)
        clearKeyBtn.BackgroundColor3 = C_DARK
        clearKeyBtn.BorderColor3 = C_OUTLINE
        clearKeyBtn.BorderSizePixel = 1
        clearKeyBtn.Font = FONT
        clearKeyBtn.TextSize = 13
        clearKeyBtn.TextColor3 = C_MUTED
        clearKeyBtn.Text = "Clear Key"
        clearKeyBtn.ZIndex = 8
        clearKeyBtn.Parent = keyBoxGroup

        local saveStatus = Instance.new("TextLabel")
        saveStatus.Size = UDim2.new(1, -24, 0, 22)
        saveStatus.Position = UDim2.new(0, 12, 0, 152)
        saveStatus.BackgroundTransparency = 1
        saveStatus.Font = FONT
        saveStatus.TextSize = 12
        saveStatus.TextXAlignment = Enum.TextXAlignment.Left
        saveStatus.Text = keyVerified and ("Saved key verified (" .. currentInfo.label .. ")") or ""
        saveStatus.TextColor3 = keyVerified and C_GREEN or C_RED
        saveStatus.ZIndex = 8
        saveStatus.Parent = keyBoxGroup

        local infoGroup = createGroupbox(settingsPage, "Key Duration & Status", UDim2.new(0, 0, 0, 232), UDim2.new(0.5, -6, 1, -232))

    local execInfoGroup = createGroupbox(settingsPage, "Information", UDim2.new(0.5, 6, 0, 232), UDim2.new(0.5, -6, 1, -232))

    local detectedExec = "Unknown"
    pcall(function()
        if type(identifyexecutor) == "function" then
            local name = identifyexecutor()
            if type(name) == "string" and #name > 0 then detectedExec = name end
        elseif type(getexecutorname) == "function" then
            local name = getexecutorname()
            if type(name) == "string" and #name > 0 then detectedExec = name end
        elseif RunService:IsStudio() then
            detectedExec = "Roblox Studio"
        end
    end)

    local execWorking = (detectedExec ~= "Unknown" and detectedExec ~= "Roblox Studio")
    local statusHex = execWorking and "rgb(0, 220, 0)" or "rgb(255, 195, 75)"
    local statusWord = execWorking and "Working" or "Limited"

    local execLbl = Instance.new("TextLabel")
    execLbl.Size = UDim2.new(1, -24, 0, 20)
    execLbl.Position = UDim2.new(0, 12, 0, 34)
    execLbl.BackgroundTransparency = 1
    execLbl.Font = FONT
    execLbl.TextSize = 13
    execLbl.RichText = true
    execLbl.TextColor3 = C_FONT
    execLbl.Text = "<b>Executor:</b> " .. tostring(detectedExec)
    execLbl.TextXAlignment = Enum.TextXAlignment.Left
    execLbl.ZIndex = 8
    execLbl.Parent = execInfoGroup

    local execStatusLbl = Instance.new("TextLabel")
    execStatusLbl.Size = UDim2.new(1, -24, 0, 20)
    execStatusLbl.Position = UDim2.new(0, 12, 0, 56)
    execStatusLbl.BackgroundTransparency = 1
    execStatusLbl.Font = FONT
    execStatusLbl.TextSize = 13
    execStatusLbl.RichText = true
    execStatusLbl.TextColor3 = C_FONT
    execStatusLbl.Text = '<b>Status:</b> <font color="' .. statusHex .. '">' .. statusWord .. '</font>'
    execStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
    execStatusLbl.ZIndex = 8
    execStatusLbl.Parent = execInfoGroup

    local execNoteLbl = Instance.new("TextLabel")
    execNoteLbl.Size = UDim2.new(1, -24, 0, 40)
    execNoteLbl.Position = UDim2.new(0, 12, 0, 80)
    execNoteLbl.BackgroundTransparency = 1
    execNoteLbl.Font = FONT
    execNoteLbl.TextSize = 13
    execNoteLbl.TextWrapped = true
    execNoteLbl.TextColor3 = Color3.fromRGB(220, 220, 225)
    execNoteLbl.Text = execWorking and "All features should work properly!" or "Running without a full executor; some features may be limited."
    execNoteLbl.TextXAlignment = Enum.TextXAlignment.Left
    execNoteLbl.TextYAlignment = Enum.TextYAlignment.Top
    execNoteLbl.ZIndex = 8
    execNoteLbl.Parent = execInfoGroup

        local infoTypeLbl = Instance.new("TextLabel")
        infoTypeLbl.Size = UDim2.new(1, -24, 0, 26)
        infoTypeLbl.Position = UDim2.new(0, 12, 0, 38)
        infoTypeLbl.BackgroundColor3 = C_DARK
        infoTypeLbl.BorderColor3 = C_OUTLINE
        infoTypeLbl.BorderSizePixel = 1
        infoTypeLbl.Font = FONT
        infoTypeLbl.TextSize = 13
        infoTypeLbl.TextColor3 = C_FONT
        infoTypeLbl.TextXAlignment = Enum.TextXAlignment.Left
        infoTypeLbl.ZIndex = 8
        infoTypeLbl.Parent = infoGroup
        local p1 = Instance.new("UIPadding"); p1.PaddingLeft = UDim.new(0, 10); p1.Parent = infoTypeLbl

        local infoDurLbl = Instance.new("TextLabel")
        infoDurLbl.Size = UDim2.new(1, -24, 0, 26)
        infoDurLbl.Position = UDim2.new(0, 12, 0, 74)
        infoDurLbl.BackgroundColor3 = C_DARK
        infoDurLbl.BorderColor3 = C_OUTLINE
        infoDurLbl.BorderSizePixel = 1
        infoDurLbl.Font = FONT
        infoDurLbl.TextSize = 13
        infoDurLbl.TextColor3 = C_FONT
        infoDurLbl.TextXAlignment = Enum.TextXAlignment.Left
        infoDurLbl.ZIndex = 8
        infoDurLbl.Parent = infoGroup
        local p2 = Instance.new("UIPadding"); p2.PaddingLeft = UDim.new(0, 10); p2.Parent = infoDurLbl

        local function refreshKeyUI()
            currentInfo = getKeyInfo(savedKey)
            keyVerified = currentInfo.valid
            if currentInfo.valid then
                keyBadge.Text = currentInfo.lifetime and "KEY: LIFETIME" or "KEY: ACTIVE"
                keyBadge.TextColor3 = C_GREEN
                keyDurBar.Text = "Key Time Left: " .. currentInfo.remainingText
                keyDurBar.TextColor3 = C_GREEN
                infoTypeLbl.Text = "Key Tier   : " .. currentInfo.label
                infoDurLbl.Text  = "Time Left  : " .. currentInfo.remainingText
                infoDurLbl.TextColor3 = C_GREEN
            elseif currentInfo.expired then
                keyBadge.Text = "KEY: EXPIRED"
                keyBadge.TextColor3 = C_RED
                keyDurBar.Text = "Key Time Left: Expired"
                keyDurBar.TextColor3 = C_RED
                infoTypeLbl.Text = "Key Tier   : " .. currentInfo.label
                infoDurLbl.Text  = "Time Left  : Expired"
                infoDurLbl.TextColor3 = C_RED
            else
                keyBadge.Text = "KEY: REQUIRED"
                keyBadge.TextColor3 = C_YELLOW
                keyDurBar.Text = "Key Time Left: Enter a valid key in Settings"
                keyDurBar.TextColor3 = C_YELLOW
                infoTypeLbl.Text = "Key Tier   : NONE"
                infoDurLbl.Text  = "Time Left  : N/A"
                infoDurLbl.TextColor3 = C_MUTED
            end
        end
        refreshKeyUI()

        local function saveAndCheckKey()
            local entered = string.gsub(keyBox.Text or "", "^%s*(.-)%s*$", "%1")
            local lowerNew = string.lower(entered)
            local lowerOld = string.lower(savedKey or "")
            savedKey = entered

            local def = KEY_DEFS[lowerNew]
            if def and not def.lifetime then
                if lowerNew ~= lowerOld or not savedActivatedAt then
                    savedActivatedAt = os.time()
                end
                persistKeyMeta(entered, savedActivatedAt)
            else
                savedActivatedAt = nil
                persistKeyMeta(entered, nil)
            end

            refreshKeyUI()
            if currentInfo.valid then
                saveStatus.TextColor3 = C_GREEN
                saveStatus.Text = "Key saved and verified! Tier: " .. currentInfo.label .. " | Time Left: " .. currentInfo.remainingText
            elseif currentInfo.expired then
                saveStatus.TextColor3 = C_RED
                saveStatus.Text = "This key has expired."
            else
                saveStatus.TextColor3 = C_RED
                saveStatus.Text = "Key saved, but it is invalid. Please enter a valid key."
            end
        end

        saveKeyBtn.MouseButton1Click:Connect(saveAndCheckKey)
        clearKeyBtn.MouseButton1Click:Connect(function()
            savedKey = ""
            savedActivatedAt = nil
            keyBox.Text = ""
            persistKeyMeta("", nil)
            refreshKeyUI()
            saveStatus.TextColor3 = C_MUTED
            saveStatus.Text = "Saved key cleared."
        end)
        keyBox.FocusLost:Connect(function(enterPressed)
            if enterPressed then saveAndCheckKey() end
        end)

        -- ==================== CREDITS TAB ====================
        local creditsGroup = createGroupbox(creditsPage, "Credits & Acknowledgements", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0))

        local creditRows = {
            { role = "Creator & Lead Developer", name = "AceX530", desc = "Street Life Remastered script, combat, ESP, gun mods, and Melancholy Universal loader." },
        }

        for idx, cr in ipairs(creditRows) do
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -24, 0, 82)
            row.Position = UDim2.new(0, 12, 0, 38 + (idx - 1) * 94)
            row.BackgroundColor3 = C_DARK
            row.BorderColor3 = C_OUTLINE
            row.BorderSizePixel = 1
            row.ZIndex = 8
            row.Parent = creditsGroup

            local rAccent = Instance.new("Frame")
            rAccent.Size = UDim2.new(0, 2, 1, 0)
            rAccent.BackgroundColor3 = C_ACCENT
            rAccent.BorderSizePixel = 0
            rAccent.ZIndex = 9
            rAccent.Parent = row

            local rName = Instance.new("TextLabel")
            rName.Size = UDim2.new(0.6, 0, 0, 22)
            rName.Position = UDim2.new(0, 12, 0, 10)
            rName.BackgroundTransparency = 1
            rName.Font = FONT
            rName.TextSize = 14
            rName.TextColor3 = C_FONT
            rName.Text = cr.name
            rName.TextXAlignment = Enum.TextXAlignment.Left
            rName.ZIndex = 9
            rName.Parent = row

            local rRole = Instance.new("TextLabel")
            rRole.Size = UDim2.new(0.38, -12, 0, 22)
            rRole.Position = UDim2.new(0.62, 0, 0, 10)
            rRole.BackgroundTransparency = 1
            rRole.Font = FONT
            rRole.TextSize = 12
            rRole.TextColor3 = Color3.fromRGB(100, 160, 255)
            rRole.Text = cr.role
            rRole.TextXAlignment = Enum.TextXAlignment.Right
            rRole.ZIndex = 9
            rRole.Parent = row

            local rDesc = Instance.new("TextLabel")
            rDesc.Size = UDim2.new(1, -24, 0, 36)
            rDesc.Position = UDim2.new(0, 12, 0, 36)
            rDesc.BackgroundTransparency = 1
            rDesc.Font = FONT
            rDesc.TextSize = 12
            rDesc.TextWrapped = true
            rDesc.TextColor3 = C_MUTED
            rDesc.Text = cr.desc
            rDesc.TextXAlignment = Enum.TextXAlignment.Left
            rDesc.ZIndex = 9
            rDesc.Parent = row
        end

        -- Game selection list population
        local selectedGame = games[1]
        local cardButtons = {}

        local function updateGameProfileLabels(g)
            detailTitle.Text = g.liveName or g.name
            if g.universeId then
                gameThumb.Image = "rbxthumb://type=GameIcon&id=" .. tostring(g.universeId) .. "&w=150&h=150"
            elseif g.placeId then
                gameThumb.Image = "rbxthumb://type=Asset&id=" .. tostring(g.placeId) .. "&w=150&h=150"
            else
                gameThumb.Image = ""
            end
            gameUpdateLbl.Text = "Game Updated  : " .. tostring(g.gameUpdated or "N/A")
            scriptUpdateLbl.Text = "Script Updated: " .. tostring(g.scriptUpdated or "N/A")
        end

        local function selectGame(g)
            selectedGame = g
            statusLbl.Text = ""
            updateGameProfileLabels(g)
            detailDesc.Text = g.description
            local st = GAME_STATUSES[g.status] or GAME_STATUSES.Soon
            detailTag.Text = "STATUS: " .. st.text
            detailTag.TextColor3 = st.color
            if g.available and g.status == "Undetected" then
                execBtn.Text = "Execute " .. g.name
                execBtn.BorderColor3 = C_ACCENT
                execBtn.TextColor3 = C_FONT
            elseif g.status == "Detected" then
                execBtn.Text = "Module Detected"
                execBtn.BorderColor3 = C_RED
                execBtn.TextColor3 = C_RED
            elseif g.status == "Down" then
                execBtn.Text = "Module Down"
                execBtn.BorderColor3 = C_YELLOW
                execBtn.TextColor3 = C_YELLOW
            else
                execBtn.Text = "Module Unavailable"
                execBtn.BorderColor3 = C_OUTLINE
                execBtn.TextColor3 = C_MUTED
            end
            for _, item in ipairs(cardButtons) do
                local isSel = (item.game == g)
                item.btn.BorderColor3 = isSel and C_ACCENT or C_OUTLINE
                item.btn.BackgroundColor3 = isSel and C_MAIN or C_DARK
                item.bar.Visible = isSel
            end
        end

        for idx, g in ipairs(games) do
            local btn = Instance.new("TextButton")
            btn.Size = UDim2.new(1, 0, 0, 56)
            btn.BackgroundColor3 = C_DARK
            btn.BorderColor3 = C_OUTLINE
            btn.BorderSizePixel = 1
            btn.AutoButtonColor = false
            btn.Text = ""
            btn.LayoutOrder = idx
            btn.ZIndex = 8
            btn.Parent = listFrame

            local selBar = Instance.new("Frame")
            selBar.Size = UDim2.new(0, 2, 1, 0)
            selBar.BackgroundColor3 = C_ACCENT
            selBar.BorderSizePixel = 0
            selBar.Visible = false
            selBar.ZIndex = 9
            selBar.Parent = btn

            local gName = Instance.new("TextLabel")
            gName.Size = UDim2.new(1, -92, 0, 20)
            gName.Position = UDim2.new(0, 10, 0, 9)
            gName.BackgroundTransparency = 1
            gName.Font = FONT
            gName.TextSize = 13
            gName.TextColor3 = C_FONT
            gName.Text = g.name
            gName.TextXAlignment = Enum.TextXAlignment.Left
            gName.ZIndex = 9
            gName.Parent = btn

            local gSub = Instance.new("TextLabel")
            gSub.Size = UDim2.new(1, -18, 0, 16)
            gSub.Position = UDim2.new(0, 10, 0, 31)
            gSub.BackgroundTransparency = 1
            gSub.Font = FONT
            gSub.TextSize = 11
            gSub.TextColor3 = C_MUTED
            gSub.Text = g.tagline
            gSub.TextXAlignment = Enum.TextXAlignment.Left
            gSub.TextTruncate = Enum.TextTruncate.AtEnd
            gSub.ZIndex = 9
            gSub.Parent = btn

            local gTag = Instance.new("TextLabel")
            gTag.Size = UDim2.new(0, 74, 0, 16)
            gTag.Position = UDim2.new(1, -80, 0, 10)
            gTag.BackgroundColor3 = C_BG
            gTag.BorderColor3 = C_OUTLINE
            gTag.BorderSizePixel = 1
            gTag.Font = FONT
            gTag.TextSize = 10
            gTag.TextColor3 = g.tagColor
            gTag.Text = g.tag
            gTag.ZIndex = 9
            gTag.Parent = btn

            table.insert(cardButtons, { game = g, btn = btn, bar = selBar })
            btn.MouseButton1Click:Connect(function()
                selectGame(g)
            end)
        end
        selectGame(detectedGame or games[1])
        switchTab("Games")

        -- Search bar filtering
        local function filterGames()
            local q = string.lower(string.gsub(searchBox.Text or "", "^%s*(.-)%s*$", "%1"))
            local visibleCount = 0
            for _, item in ipairs(cardButtons) do
                local match = (q == "")
                    or (string.find(string.lower(item.game.name), q, 1, true) ~= nil)
                    or (string.find(string.lower(item.game.tagline), q, 1, true) ~= nil)
                item.btn.Visible = match
                if match then visibleCount = visibleCount + 1 end
            end
            noMatchLbl.Visible = (visibleCount == 0)
            listFrame.CanvasSize = UDim2.new(0, 0, 0, visibleCount * 62 + 8)
        end
        searchBox:GetPropertyChangedSignal("Text"):Connect(filterGames)

        -- Live 1-second timer to update remaining key duration & game profile metadata
        task.spawn(function()
            while loaderOpen do
                task.wait(1)
                if not loaderOpen then break end
                refreshKeyUI()
                if selectedGame then
                    updateGameProfileLabels(selectedGame)
                end
            end
        end)

        -- Rainbow border shimmer + smooth drag update & mouse unlock while open
        local borderConn = RunService.RenderStepped:Connect(function()
            if not loaderOpen or loaderMinimized then
                draggingMenu = false
                return
            end
            inner.BorderColor3 = Color3.fromHSV((tick() * 0.1) % 1, 0.72, 0.98)
            UserInputService.MouseIconEnabled = true
            if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
                UserInputService.MouseBehavior = Enum.MouseBehavior.Default
            end
            if draggingMenu then
                if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
                    draggingMenu = false
                else
                    local delta = UserInputService:GetMouseLocation() - dragStartMouse
                    outer.Position = UDim2.new(
                        dragStartPos.X.Scale,
                        dragStartPos.X.Offset + delta.X,
                        dragStartPos.Y.Scale,
                        dragStartPos.Y.Offset + delta.Y
                    )
                end
            end
        end)

        local decision = nil
        execBtn.MouseButton1Click:Connect(function()
            if not selectedGame or not selectedGame.available or selectedGame.status ~= "Undetected" then
                if selectedGame and selectedGame.status == "Detected" then
                    statusLbl.Text = selectedGame.name .. " is currently Detected and disabled for safety."
                elseif selectedGame and selectedGame.status == "Down" then
                    statusLbl.Text = selectedGame.name .. " is currently Down for maintenance."
                else
                    statusLbl.Text = "That game module isn't ready yet — select Street Life Remastered."
                end
                return
            end
            if not detectedGame or detectedGame ~= selectedGame then
                statusLbl.Text = "You must be in " .. selectedGame.name .. " to load this script."
                return
            end
            refreshKeyUI()
            if not keyVerified then
                statusLbl.Text = "Please enter and save a valid key in Settings first."
                switchTab("Settings")
                return
            end
            decision = true
        end)

        closeBtn.MouseButton1Click:Connect(function()
            loaderMinimized = true
            draggingMenu = false
            bg.Modal = false
            bg.Visible = false
            outer.Visible = false
            reopenBox.Visible = true
        end)

        reopenBox.MouseButton1Click:Connect(function()
            loaderMinimized = false
            reopenBox.Visible = false
            bg.Modal = true
            bg.Visible = true
            outer.Visible = true
        end)

        repeat task.wait(0.05) until decision ~= nil
        loaderOpen = false
        bg.Modal = false
        if borderConn then borderConn:Disconnect() end
        if starsConn then starsConn:Disconnect() end
        if dragEndConn then dragEndConn:Disconnect() end
        pcall(function() loaderGui:Destroy() end)
        if not decision then return nil end
        return selectedGame and selectedGame.id or "street_life"
    end

    local SelectedGameId = PromptMelancholyUniversalMenu()
    if not SelectedGameId then
        return
    end

    local function playMelancholyIntroVoice()
        task.spawn(function()
            local played = false
            local customAssetFn = (type(getcustomasset) == "function" and getcustomasset)
                or (type(getsynasset) == "function" and getsynasset)

            if customAssetFn and type(writefile) == "function" then
                local reqFn = (type(request) == "function" and request)
                    or (type(http_request) == "function" and http_request)
                    or (syn and type(syn.request) == "function" and syn.request)
                local ttsSources = {
                    { url = "https://translate.google.com/translate_tts?ie=UTF-8&q=Melancholy&tl=en-US&client=tw-ob", file = "melancholy_intro_us_female.mp3" },
                    { url = "https://ssl.gstatic.com/dictionary/static/sounds/20200429/melancholy--_us_1.mp3", file = "melancholy_intro_studio.mp3" },
                    { url = "https://dict.youdao.com/dictvoice?audio=Melancholy&type=2", file = "melancholy_intro_youdao.mp3" },
                }
                for _, src in ipairs(ttsSources) do
                    if played then break end
                    pcall(function()
                        local assetId = nil
                        if type(isfile) == "function" and isfile(src.file) then
                            assetId = customAssetFn(src.file)
                        end
                        if not assetId or assetId == "" then
                            local body = nil
                            if reqFn then
                                local res = reqFn({ Url = src.url, Method = "GET" })
                                local okStatus = (res and (res.StatusCode == nil or res.StatusCode == 200) and res.Success ~= false)
                                if okStatus and type(res.Body) == "string" and #res.Body > 512 then
                                    body = res.Body
                                end
                            else
                                local res = game:HttpGet(src.url)
                                if type(res) == "string" and #res > 512 then
                                    body = res
                                end
                            end
                            if body then
                                writefile(src.file, body)
                                assetId = customAssetFn(src.file)
                            end
                        end
                        if assetId and assetId ~= "" then
                            local SoundService = game:GetService("SoundService")
                            local snd = Instance.new("Sound")
                            snd.SoundId = assetId
                            snd.Volume = 3
                            snd.PlaybackSpeed = 1
                            snd.Parent = SoundService
                            snd:Play()
                            played = true
                            task.delay(5, function()
                                pcall(function() snd:Destroy() end)
                            end)
                        end
                    end)
                end
            end

            if not played then
                pcall(function()
                    local SoundService = game:GetService("SoundService")
                    local tts = Instance.new("AudioTextToSpeech")
                    tts.Text = "Melancholy"
                    tts.VoiceId = "4" -- US Female
                    tts.Volume = 1
                    tts.Parent = SoundService

                    local out = Instance.new("AudioDeviceOutput")
                    out.Parent = SoundService

                    local wire = Instance.new("Wire")
                    wire.SourceInstance = tts
                    wire.TargetInstance = out
                    wire.Parent = tts

                    tts:Play()
                    task.delay(4, function()
                        pcall(function() tts:Destroy() end)
                        pcall(function() out:Destroy() end)
                    end)
                end)
            end
        end)
    end

    PlayStormIntro(playMelancholyIntroVoice)

    -- ============================================================================
    -- UI
    -- ============================================================================
    -- ============================================================================
    -- Palette. Linoria reads these colour fields while it builds each widget, so they
    -- are set before the window exists and every toggle, slider, groupbox and the
    -- watermark come out in these colours. Change CONFIG.Theme to switch the whole
    -- menu: "Street" (default), "Emerald", "Ice", "Blood".
    -- ============================================================================
    local PALETTES = {
        Default = {
            Accent = Color3.fromRGB(0, 85, 255),
            Main = Color3.fromRGB(28, 28, 28),
            Background = Color3.fromRGB(20, 20, 20),
            Outline = Color3.fromRGB(50, 50, 50),
            Font = Color3.fromRGB(255, 255, 255),
        },
        BBot = {
            Accent = Color3.fromRGB(235, 77, 75),
            Main = Color3.fromRGB(30, 30, 30),
            Background = Color3.fromRGB(20, 20, 20),
            Outline = Color3.fromRGB(60, 60, 60),
            Font = Color3.fromRGB(255, 255, 255),
        },
        Fatality = {
            Accent = Color3.fromRGB(197, 37, 89),
            Main = Color3.fromRGB(25, 18, 36),
            Background = Color3.fromRGB(18, 12, 27),
            Outline = Color3.fromRGB(55, 40, 75),
            Font = Color3.fromRGB(255, 255, 255),
        },
        Jester = {
            Accent = Color3.fromRGB(219, 102, 110),
            Main = Color3.fromRGB(36, 30, 48),
            Background = Color3.fromRGB(24, 20, 32),
            Outline = Color3.fromRGB(65, 54, 85),
            Font = Color3.fromRGB(255, 255, 255),
        },
        Mint = {
            Accent = Color3.fromRGB(46, 204, 113),
            Main = Color3.fromRGB(25, 30, 28),
            Background = Color3.fromRGB(17, 22, 20),
            Outline = Color3.fromRGB(45, 60, 50),
            Font = Color3.fromRGB(255, 255, 255),
        },
        ["Tokyo Night"] = {
            Accent = Color3.fromRGB(122, 162, 247),
            Main = Color3.fromRGB(26, 27, 38),
            Background = Color3.fromRGB(19, 20, 29),
            Outline = Color3.fromRGB(50, 54, 76),
            Font = Color3.fromRGB(192, 202, 245),
        },
        Ubuntu = {
            Accent = Color3.fromRGB(233, 84, 32),
            Main = Color3.fromRGB(44, 0, 30),
            Background = Color3.fromRGB(30, 0, 20),
            Outline = Color3.fromRGB(80, 20, 55),
            Font = Color3.fromRGB(255, 255, 255),
        },
        Quartz = {
            Accent = Color3.fromRGB(142, 68, 173),
            Main = Color3.fromRGB(35, 30, 42),
            Background = Color3.fromRGB(25, 20, 30),
            Outline = Color3.fromRGB(65, 50, 75),
            Font = Color3.fromRGB(255, 255, 255),
        },
        Street = {
            Accent = Color3.fromRGB(226, 170, 66),
            Main = Color3.fromRGB(26, 24, 22),
            Background = Color3.fromRGB(18, 17, 16),
            Outline = Color3.fromRGB(58, 52, 44),
            Font = Color3.fromRGB(240, 235, 226),
        },
        Emerald = {
            Accent = Color3.fromRGB(0, 255, 170),
            Main = Color3.fromRGB(30, 30, 36),
            Background = Color3.fromRGB(22, 22, 27),
            Outline = Color3.fromRGB(54, 54, 66),
            Font = Color3.fromRGB(232, 232, 240),
        },
        Ice = {
            Accent = Color3.fromRGB(86, 180, 255),
            Main = Color3.fromRGB(22, 27, 34),
            Background = Color3.fromRGB(16, 20, 26),
            Outline = Color3.fromRGB(46, 60, 76),
            Font = Color3.fromRGB(226, 236, 246),
        },
        Blood = {
            Accent = Color3.fromRGB(224, 72, 72),
            Main = Color3.fromRGB(30, 22, 22),
            Background = Color3.fromRGB(20, 15, 15),
            Outline = Color3.fromRGB(64, 44, 44),
            Font = Color3.fromRGB(244, 230, 230),
        },
        Purple = {
            Accent = Color3.fromRGB(168, 85, 247),
            Main = Color3.fromRGB(24, 20, 30),
            Background = Color3.fromRGB(16, 14, 22),
            Outline = Color3.fromRGB(56, 46, 74),
            Font = Color3.fromRGB(240, 235, 248),
        },
        Midnight = {
            Accent = Color3.fromRGB(0, 140, 255),
            Main = Color3.fromRGB(18, 18, 22),
            Background = Color3.fromRGB(12, 12, 15),
            Outline = Color3.fromRGB(38, 42, 54),
            Font = Color3.fromRGB(235, 235, 242),
        },
        Sunset = {
            Accent = Color3.fromRGB(255, 110, 60),
            Main = Color3.fromRGB(28, 22, 22),
            Background = Color3.fromRGB(18, 14, 14),
            Outline = Color3.fromRGB(64, 46, 46),
            Font = Color3.fromRGB(245, 235, 235),
        },
        Cyberpunk = {
            Accent = Color3.fromRGB(255, 0, 128),
            Main = Color3.fromRGB(25, 20, 32),
            Background = Color3.fromRGB(16, 12, 22),
            Outline = Color3.fromRGB(68, 35, 78),
            Font = Color3.fromRGB(250, 235, 245),
        },
        Nord = {
            Accent = Color3.fromRGB(136, 192, 208),
            Main = Color3.fromRGB(36, 41, 51),
            Background = Color3.fromRGB(27, 31, 38),
            Outline = Color3.fromRGB(59, 66, 82),
            Font = Color3.fromRGB(236, 239, 244),
        },
        Dracula = {
            Accent = Color3.fromRGB(189, 147, 249),
            Main = Color3.fromRGB(40, 42, 54),
            Background = Color3.fromRGB(28, 29, 38),
            Outline = Color3.fromRGB(68, 71, 90),
            Font = Color3.fromRGB(248, 248, 242),
        },
        Monochrome = {
            Accent = Color3.fromRGB(240, 240, 240),
            Main = Color3.fromRGB(26, 26, 28),
            Background = Color3.fromRGB(16, 16, 18),
            Outline = Color3.fromRGB(50, 50, 54),
            Font = Color3.fromRGB(245, 245, 245),
        },
        Catppuccin = {
            Accent = Color3.fromRGB(203, 166, 247),
            Main = Color3.fromRGB(30, 30, 46),
            Background = Color3.fromRGB(17, 17, 27),
            Outline = Color3.fromRGB(49, 50, 68),
            Font = Color3.fromRGB(205, 214, 244),
        },
        RoseGold = {
            Accent = Color3.fromRGB(244, 143, 177),
            Main = Color3.fromRGB(28, 22, 26),
            Background = Color3.fromRGB(19, 15, 18),
            Outline = Color3.fromRGB(60, 42, 52),
            Font = Color3.fromRGB(248, 235, 240),
        },
        Toxic = {
            Accent = Color3.fromRGB(170, 255, 0),
            Main = Color3.fromRGB(20, 24, 18),
            Background = Color3.fromRGB(14, 17, 12),
            Outline = Color3.fromRGB(45, 58, 38),
            Font = Color3.fromRGB(235, 245, 225),
        },
        Oceanic = {
            Accent = Color3.fromRGB(0, 210, 211),
            Main = Color3.fromRGB(18, 28, 35),
            Background = Color3.fromRGB(11, 19, 24),
            Outline = Color3.fromRGB(35, 58, 68),
            Font = Color3.fromRGB(225, 242, 245),
        },
        Gruvbox = {
            Accent = Color3.fromRGB(250, 189, 47),
            Main = Color3.fromRGB(40, 40, 40),
            Background = Color3.fromRGB(29, 32, 33),
            Outline = Color3.fromRGB(60, 56, 54),
            Font = Color3.fromRGB(235, 219, 178),
        },
        Cherry = {
            Accent = Color3.fromRGB(255, 51, 102),
            Main = Color3.fromRGB(30, 20, 24),
            Background = Color3.fromRGB(20, 13, 16),
            Outline = Color3.fromRGB(65, 38, 48),
            Font = Color3.fromRGB(250, 230, 236),
        },
    }

    local palette = PALETTES[CONFIG.Theme] or PALETTES.Street
    Library.AccentColor = palette.Accent
    Library.AccentColorDark = Library:GetDarkerColor(palette.Accent)
    Library.MainColor = palette.Main
    Library.BackgroundColor = palette.Background
    Library.OutlineColor = palette.Outline
    Library.FontColor = palette.Font

    trace("palette: " .. CONFIG.Theme)
    trace("building window")

    local resolvedGameName = GameName or CONFIG.Game or "Street Life Remastered"

    local Window = Library:CreateWindow({
        Title = resolvedGameName,
        Author = "Made by AceX530",
        Center = true,
        AutoShow = true,
        TabPadding = 8,
        MenuFadeTime = 0.2,
    })

    if Library.ScreenGui then
        Library.ScreenGui.IgnoreGuiInset = true

        local menuShadow = Instance.new("Frame")
        menuShadow.Name = "Melancholy_MenuShadow"
        menuShadow.Size = UDim2.new(1, 0, 1, 0)
        menuShadow.BackgroundColor3 = Color3.new(0, 0, 0)
        menuShadow.BackgroundTransparency = 0.32
        menuShadow.BorderSizePixel = 0
        menuShadow.ZIndex = -1
        menuShadow.Visible = Library.MainOuter ~= nil and Library.MainOuter.Visible == true
        menuShadow.Parent = Library.ScreenGui

        if Library.MainOuter then
            local menuDropLayers = {
                { pad = 8,  trans = 0.45 },
                { pad = 16, trans = 0.65 },
                { pad = 26, trans = 0.80 },
                { pad = 38, trans = 0.90 },
            }
            for _, sl in ipairs(menuDropLayers) do
                local sh = Instance.new("Frame")
                sh.Name = "Melancholy_WindowShadow"
                sh.Size = UDim2.new(1, sl.pad * 2, 1, sl.pad * 2)
                sh.Position = UDim2.new(0, -sl.pad, 0, -sl.pad + 3)
                sh.BackgroundColor3 = Color3.new(0, 0, 0)
                sh.BackgroundTransparency = sl.trans
                sh.BorderSizePixel = 0
                sh.ZIndex = 0
                sh.Parent = Library.MainOuter
            end
        end

        local shadowConn = RunService.RenderStepped:Connect(function()
            if not menuShadow.Parent then return end
            menuShadow.Visible = Library.MainOuter ~= nil and Library.MainOuter.Visible == true
        end)
        Library:GiveSignal(shadowConn)
    end

    if CreateRainbowStarsController and Library.ScreenGui then
        local menuStarsConn = CreateRainbowStarsController(Library.ScreenGui, function()
            return Library.MainOuter ~= nil and Library.MainOuter.Visible == true
        end, 0)
        if menuStarsConn then
            Library:GiveSignal(menuStarsConn)
        end
    end

    if SelectedGameId == "project_intercept" then
        local PI_State = {
            AutoCraft = false,
            AutoSell = false,
            AutoLoad = false,
            AutoBuyDefenseRockets = false,
            AutoLaunch = false,
            AutoFire = false,
            AutoResearch = false,
            AutoClaimQuests = false,
            CraftRocket = "--",
            Target = "--",
            SelectSource = "--",
            PlaceBuild = false,
            FileName = "melancholy",
            Visual = {
                Fullbright = false,
                Brightness = 2,
                RemoveFog = false,
                NoShadows = false,
                RemovePostEffects = false,
                RemoveGrass = false,
                CustomTime = false,
                TimeOfDay = 14,
            },
        }

        local Lighting = game:GetService("Lighting")
        local ReplicatedStorage = game:GetService("ReplicatedStorage")
        local Workspace = game:GetService("Workspace")
        local SavedLightingProps = nil
        local SavedAtmosphereProps = {}
        local SavedPostEffectState = {}
        local SavedTerrainDecoration = nil

        local function CapturePILighting()
            if SavedLightingProps or not Lighting then return end
            SavedLightingProps = {
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
                Brightness = Lighting.Brightness,
                ClockTime = Lighting.ClockTime,
                GlobalShadows = Lighting.GlobalShadows,
                ExposureCompensation = Lighting.ExposureCompensation,
                FogEnd = Lighting.FogEnd,
                FogStart = Lighting.FogStart,
            }
        end

        local function RestorePILighting()
            if SavedLightingProps and Lighting then
                pcall(function()
                    Lighting.Ambient = SavedLightingProps.Ambient
                    Lighting.OutdoorAmbient = SavedLightingProps.OutdoorAmbient
                    Lighting.Brightness = SavedLightingProps.Brightness
                    Lighting.ClockTime = SavedLightingProps.ClockTime
                    Lighting.GlobalShadows = SavedLightingProps.GlobalShadows
                    Lighting.ExposureCompensation = SavedLightingProps.ExposureCompensation
                    Lighting.FogEnd = SavedLightingProps.FogEnd
                    Lighting.FogStart = SavedLightingProps.FogStart
                end)
            end
            for inst, props in pairs(SavedAtmosphereProps) do
                pcall(function()
                    if inst and inst.Parent then
                        inst.Density = props.Density
                        inst.Offset = props.Offset
                        inst.Haze = props.Haze
                        inst.Glare = props.Glare
                    end
                end)
            end
            table.clear(SavedAtmosphereProps)
            for inst, wasEnabled in pairs(SavedPostEffectState) do
                pcall(function()
                    if inst and inst.Parent then inst.Enabled = wasEnabled end
                end)
            end
            table.clear(SavedPostEffectState)
            if SavedTerrainDecoration ~= nil then
                pcall(function()
                    local terrain = Workspace:FindFirstChildOfClass("Terrain")
                    if terrain and type(sethiddenproperty) == "function" then
                        sethiddenproperty(terrain, "Decoration", SavedTerrainDecoration)
                    end
                end)
                SavedTerrainDecoration = nil
            end
        end

        local function UpdatePIVisuals()
            if not Lighting then return end
            local v = PI_State.Visual
            local anyActive = v.Fullbright or v.RemoveFog or v.NoShadows or v.RemovePostEffects or v.RemoveGrass or v.CustomTime
            if not anyActive then
                if SavedLightingProps then
                    RestorePILighting()
                    SavedLightingProps = nil
                end
                return
            end
            CapturePILighting()
            pcall(function()
                if v.Fullbright then
                    Lighting.Brightness = v.Brightness or 2
                    Lighting.Ambient = Color3.fromRGB(255, 255, 255)
                    Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
                    Lighting.GlobalShadows = false
                    Lighting.ExposureCompensation = 0.2
                    if not v.CustomTime then Lighting.ClockTime = 14 end
                elseif SavedLightingProps then
                    Lighting.Brightness = SavedLightingProps.Brightness
                    Lighting.Ambient = SavedLightingProps.Ambient
                    Lighting.OutdoorAmbient = SavedLightingProps.OutdoorAmbient
                    Lighting.ExposureCompensation = SavedLightingProps.ExposureCompensation
                    Lighting.GlobalShadows = v.NoShadows and false or SavedLightingProps.GlobalShadows
                end
                if v.CustomTime then
                    Lighting.ClockTime = v.TimeOfDay or 14
                elseif not v.Fullbright and SavedLightingProps then
                    Lighting.ClockTime = SavedLightingProps.ClockTime
                end
                if v.NoShadows then
                    Lighting.GlobalShadows = false
                end
                if v.RemoveFog then
                    Lighting.FogEnd = 100000
                    Lighting.FogStart = 100000
                    for _, child in ipairs(Lighting:GetChildren()) do
                        if child:IsA("Atmosphere") then
                            if not SavedAtmosphereProps[child] then
                                SavedAtmosphereProps[child] = {
                                    Density = child.Density, Offset = child.Offset,
                                    Haze = child.Haze, Glare = child.Glare,
                                }
                            end
                            child.Density = 0; child.Offset = 0; child.Haze = 0; child.Glare = 0
                        end
                    end
                elseif SavedLightingProps then
                    Lighting.FogEnd = SavedLightingProps.FogEnd
                    Lighting.FogStart = SavedLightingProps.FogStart
                    for inst, props in pairs(SavedAtmosphereProps) do
                        if inst and inst.Parent then
                            inst.Density = props.Density; inst.Offset = props.Offset
                            inst.Haze = props.Haze; inst.Glare = props.Glare
                        end
                    end
                end
                if v.RemovePostEffects then
                    for _, child in ipairs(Lighting:GetChildren()) do
                        if child:IsA("BloomEffect") or child:IsA("BlurEffect") or child:IsA("ColorCorrectionEffect")
                            or child:IsA("DepthOfFieldEffect") or child:IsA("SunRaysEffect") then
                            if SavedPostEffectState[child] == nil then
                                SavedPostEffectState[child] = child.Enabled
                            end
                            child.Enabled = false
                        end
                    end
                else
                    for inst, wasEnabled in pairs(SavedPostEffectState) do
                        if inst and inst.Parent then inst.Enabled = wasEnabled end
                    end
                end
                if v.RemoveGrass then
                    local terrain = Workspace:FindFirstChildOfClass("Terrain")
                    if terrain and type(gethiddenproperty) == "function" and type(sethiddenproperty) == "function" then
                        if SavedTerrainDecoration == nil then
                            SavedTerrainDecoration = gethiddenproperty(terrain, "Decoration")
                        end
                        sethiddenproperty(terrain, "Decoration", false)
                    end
                elseif SavedTerrainDecoration ~= nil then
                    local terrain = Workspace:FindFirstChildOfClass("Terrain")
                    if terrain and type(sethiddenproperty) == "function" then
                        sethiddenproperty(terrain, "Decoration", SavedTerrainDecoration)
                    end
                    SavedTerrainDecoration = nil
                end
            end)
        end

        local function tryFirePIRemote(keywords, ...)
            local args = { ... }
            pcall(function()
                if not ReplicatedStorage then return end
                for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
                    if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
                        local lowerName = string.lower(desc.Name)
                        for _, kw in ipairs(keywords) do
                            if string.find(lowerName, kw, 1, true) then
                                if desc:IsA("RemoteEvent") then
                                    desc:FireServer(table.unpack(args))
                                else
                                    task.spawn(function() pcall(function() desc:InvokeServer(table.unpack(args)) end) end)
                                end
                                break
                            end
                        end
                    end
                end
            end)
        end

        local MainTab = Window:AddTab("Main")
        local BuildTab = Window:AddTab("Build")
        local VisualsTab = Window:AddTab("Visuals")
        local SettingsTab = Window:AddTab("Settings")

        -- ==================== MAIN TAB (Autofarm + Config) ====================
        local AutofarmBox = MainTab:AddLeftGroupbox("Autofarm")
        AutofarmBox:AddToggle("PI_AutoCraft", {
            Text = "Auto Craft", Default = false,
            Callback = function(v) PI_State.AutoCraft = v end,
        })
        AutofarmBox:AddToggle("PI_AutoSell", {
            Text = "Auto Sell", Default = false,
            Callback = function(v) PI_State.AutoSell = v end,
        })
        AutofarmBox:AddToggle("PI_AutoLoad", {
            Text = "Auto Load", Default = false,
            Callback = function(v) PI_State.AutoLoad = v end,
        })
        AutofarmBox:AddToggle("PI_AutoBuyDefense", {
            Text = "Auto Buy Defense Rockets", Default = false,
            Callback = function(v) PI_State.AutoBuyDefenseRockets = v end,
        })
        AutofarmBox:AddToggle("PI_AutoLaunch", {
            Text = "Auto Launch", Default = false,
            Callback = function(v) PI_State.AutoLaunch = v end,
        })
        AutofarmBox:AddToggle("PI_AutoFire", {
            Text = "Auto Fire", Default = false,
            Callback = function(v) PI_State.AutoFire = v end,
        })
        AutofarmBox:AddToggle("PI_AutoResearch", {
            Text = "Auto Research", Default = false,
            Callback = function(v) PI_State.AutoResearch = v end,
        })
        AutofarmBox:AddToggle("PI_AutoClaimQuests", {
            Text = "Auto Claim Quests", Default = false,
            Callback = function(v) PI_State.AutoClaimQuests = v end,
        })

        local function getTargetOptions()
            local list = { "--", "Nearest" }
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= LocalPlayer then
                    table.insert(list, p.Name)
                end
            end
            return list
        end

        local ConfigBox = MainTab:AddRightGroupbox("Config")
        ConfigBox:AddDropdown("PI_CraftRocket", {
            Values = { "--", "Standard Rocket", "Interceptor", "Defense Rocket", "Heavy Rocket", "Cluster Rocket" },
            Default = 1,
            Multi = false,
            Text = "Craft Rocket",
            Callback = function(v) PI_State.CraftRocket = v end,
        })
        local targetDrop = ConfigBox:AddDropdown("PI_Target", {
            Values = getTargetOptions(),
            Default = 1,
            Multi = false,
            Text = "Target",
            Callback = function(v) PI_State.Target = v end,
        })

        local pAddedConn = Players.PlayerAdded:Connect(function()
            pcall(function() targetDrop:SetValues(getTargetOptions()) end)
        end)
        local pRemovedConn = Players.PlayerRemoving:Connect(function()
            pcall(function() targetDrop:SetValues(getTargetOptions()) end)
        end)

        -- ==================== BUILD TAB ====================
        local BuildBox = BuildTab:AddLeftGroupbox("Build")
        BuildBox:AddDropdown("PI_SelectSource", {
            Values = { "--", "Local File", "Current Plot", "Clipboard" },
            Default = 1,
            Multi = false,
            Text = "Select Source",
            Callback = function(v) PI_State.SelectSource = v end,
        })
        BuildBox:AddToggle("PI_PlaceBuild", {
            Text = "Place Build", Default = false,
            Callback = function(v) PI_State.PlaceBuild = v end,
        })
        BuildBox:AddInput("PI_FileName", {
            Default = "melancholy",
            Numeric = false,
            Finished = false,
            Text = "File Name",
            Placeholder = "File name...",
            Callback = function(v) PI_State.FileName = (v and #v > 0) and v or "melancholy" end,
        })
        BuildBox:AddButton({
            Text = "Save Build",
            Func = function()
                pcall(function()
                    if type(writefile) == "function" then
                        if type(isfolder) == "function" and type(makefolder) == "function" then
                            if not isfolder("Melancholy") then makefolder("Melancholy") end
                            if not isfolder("Melancholy/builds") then makefolder("Melancholy/builds") end
                        end
                        writefile("Melancholy/builds/" .. tostring(PI_State.FileName) .. ".txt", "-- Saved build: " .. tostring(PI_State.FileName))
                    end
                end)
                tryFirePIRemote({ "savebuild", "save" }, PI_State.FileName)
                Library:Notify("Saved build: " .. tostring(PI_State.FileName), 3)
            end,
        })
        BuildBox:AddButton({
            Text = "Buy Missing Material",
            Func = function()
                tryFirePIRemote({ "buymissing", "buymaterial", "material" })
                Library:Notify("Requested missing materials.", 2.5)
            end,
        })
        BuildBox:AddButton({
            Text = "Assemble Missing Material",
            Func = function()
                tryFirePIRemote({ "assemble", "craftmaterial" })
                Library:Notify("Requested material assembly.", 2.5)
            end,
        })
        BuildBox:AddButton({
            Text = "Pick Up All",
            Func = function()
                tryFirePIRemote({ "pickupall", "pickup" })
                Library:Notify("Requested Pick Up All.", 2.5)
            end,
        })

        -- ==================== VISUALS TAB (Fullbright & World Visuals) ====================
        local PIWorldBox = VisualsTab:AddLeftGroupbox("World & Visual Effects")
        PIWorldBox:AddToggle("PI_Fullbright", {
            Text = "Fullbright", Default = false,
            Tooltip = "Removes darkness and illuminates the entire map.",
            Callback = function(v) PI_State.Visual.Fullbright = v; UpdatePIVisuals() end,
        })
        PIWorldBox:AddSlider("PI_Brightness", {
            Text = "Fullbright Brightness", Default = 2, Min = 0.5, Max = 5.0, Rounding = 1,
            Callback = function(v) PI_State.Visual.Brightness = v; UpdatePIVisuals() end,
        })
        PIWorldBox:AddToggle("PI_RemoveFog", {
            Text = "Remove Fog", Default = false,
            Callback = function(v) PI_State.Visual.RemoveFog = v; UpdatePIVisuals() end,
        })
        PIWorldBox:AddToggle("PI_NoShadows", {
            Text = "No Shadows", Default = false,
            Callback = function(v) PI_State.Visual.NoShadows = v; UpdatePIVisuals() end,
        })
        PIWorldBox:AddToggle("PI_RemovePost", {
            Text = "Remove Blur & Glare", Default = false,
            Callback = function(v) PI_State.Visual.RemovePostEffects = v; UpdatePIVisuals() end,
        })
        PIWorldBox:AddToggle("PI_RemoveGrass", {
            Text = "Remove Grass", Default = false,
            Callback = function(v) PI_State.Visual.RemoveGrass = v; UpdatePIVisuals() end,
        })
        PIWorldBox:AddDivider()
        PIWorldBox:AddToggle("PI_CustomTime", {
            Text = "Custom Time of Day", Default = false,
            Callback = function(v) PI_State.Visual.CustomTime = v; UpdatePIVisuals() end,
        })
        PIWorldBox:AddSlider("PI_TimeOfDay", {
            Text = "Time of Day (hr)", Default = 14, Min = 0, Max = 24, Rounding = 1,
            Callback = function(v) PI_State.Visual.TimeOfDay = v; UpdatePIVisuals() end,
        })

        -- ==================== SETTINGS TAB ====================
        local PIMenuBox = SettingsTab:AddLeftGroupbox("Menu")
        PIMenuBox:AddButton({
            Text = "Unload",
            Func = function() Library:Unload() end,
        })
        PIMenuBox:AddLabel("Menu Keybind"):AddKeyPicker("MenuKeybind", {
            Default = "End", SyncToggleState = false, Mode = "Toggle", Text = "Menu Keybind",
        })

        local PIInfoBox = SettingsTab:AddRightGroupbox("Information")
        PIInfoBox:AddLabel("Melancholy | Project Intercept")
        PIInfoBox:AddLabel("Game: " .. (GameName or "Project Intercept"))
        PIInfoBox:AddLabel("Operator: " .. (OperatorName or "Operator"))

        pcall(function()
            if ThemeManager then
                ThemeManager:SetLibrary(Library)
                ThemeManager:SetFolder("Melancholy/project_intercept")
            end
            if SaveManager then
                SaveManager:SetLibrary(Library)
                SaveManager:SetFolder("Melancholy/project_intercept/configs")
                SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
                SaveManager:BuildConfigSection(SettingsTab)
            end
            if ThemeManager then ThemeManager:ApplyToTab(SettingsTab) end
            if SaveManager then SaveManager:LoadAutoloadConfig() end
        end)

        Library.ToggleKeybind = Options and Options.MenuKeybind
        local piToggleConn = UserInputService.InputBegan:Connect(function(input)
            local key = Options and Options.MenuKeybind and Options.MenuKeybind.Value
            if key and input.KeyCode and input.KeyCode.Name == key then
                Library:Toggle()
            end
        end)

        local piVisualConn = RunService.RenderStepped:Connect(function()
            local v = PI_State.Visual
            if v.Fullbright or v.RemoveFog or v.NoShadows or v.RemovePostEffects or v.RemoveGrass or v.CustomTime then
                UpdatePIVisuals()
            end
        end)

        local piRunning = true
        task.spawn(function()
            while piRunning do
                task.wait(0.6)
                if not piRunning then break end
                if PI_State.AutoCraft and PI_State.CraftRocket ~= "--" then
                    tryFirePIRemote({ "craft" }, PI_State.CraftRocket)
                end
                if PI_State.AutoSell then tryFirePIRemote({ "sell" }) end
                if PI_State.AutoLoad then tryFirePIRemote({ "load" }) end
                if PI_State.AutoBuyDefenseRockets then tryFirePIRemote({ "defense", "buyrocket" }) end
                if PI_State.AutoLaunch then tryFirePIRemote({ "launch" }) end
                if PI_State.AutoFire then tryFirePIRemote({ "fire" }, PI_State.Target) end
                if PI_State.AutoResearch then tryFirePIRemote({ "research" }) end
                if PI_State.AutoClaimQuests then tryFirePIRemote({ "quest", "claim" }) end
                if PI_State.PlaceBuild then tryFirePIRemote({ "placebuild", "place" }, PI_State.FileName) end
            end
        end)

        Library:OnUnload(function()
            piRunning = false
            if piVisualConn then pcall(function() piVisualConn:Disconnect() end) end
            RestorePILighting()
            if piToggleConn then pcall(function() piToggleConn:Disconnect() end) end
            if pAddedConn then pcall(function() pAddedConn:Disconnect() end) end
            if pRemovedConn then pcall(function() pRemovedConn:Disconnect() end) end
        end)

        return
    end

    local isBreakout = (SelectedGameId == "breakout")
    local CombatTab   = Window:AddTab("Combat")
    local VisualsTab  = Window:AddTab("Visuals")
    local GunModsTab  = Window:AddTab("Gun Mods")
    local PlayerTab   = Window:AddTab("Player")
    local SettingsTab = Window:AddTab("Settings")

    local Tabs = {
        Combat = CombatTab,
        Visuals = VisualsTab,
        ESP = VisualsTab,
        GunMods = GunModsTab,
        Player = PlayerTab,
        Settings = SettingsTab,
        ["UI Settings"] = SettingsTab,
    }

    trace("tabs ready")

    -- Gun Mods -----------------------------------------------------------------
    if Tabs.GunMods then
    local WeaponBox = Tabs.GunMods:AddLeftGroupbox("Weapon Modifications")

    WeaponBox:AddToggle("InfiniteAmmo", {
        Text = "Infinite ammo",
        Default = false,
        Tooltip = "Tops up ammo values on the equipped tool",
    })

    WeaponBox:AddToggle("NoRecoil", {
        Text = "No recoil",
        Default = false,
        Tooltip = "Prevents gun recoil",
    })

    WeaponBox:AddToggle("FastReload", {
        Text = "Fast reload",
        Default = false,
        Tooltip = "Speeds up any playing animation named 'reload'",
    })

    WeaponBox:AddSlider("ReloadSpeed", {
        Text = "Reload speed",
        Default = 2,
        Min = 1,
        Max = 5,
        Rounding = 1,
        Suffix = "x",
    })

    WeaponBox:AddDivider()

    WeaponBox:AddButton({
        Text = "Scan names",
        Func = function()
            if scanForNames then
                scanForNames()
            end
        end,
        Tooltip = "Prints real ammo/stamina/weapon names to the console",
    })
    end

    trace("combat tab ready")

    -- Visuals ------------------------------------------------------------------
    trace("visuals tab ready")

    -- ============================================================================
    -- Flag mirroring (kept in local table to avoid anti-cheat attribute detection)
    -- ============================================================================
    local AdminFlags = {}
    for _, flag in ipairs(FLAGS) do
        local toggle = Toggles[flag]
        if toggle then
            AdminFlags["Admin" .. flag] = toggle.Value
            toggle:OnChanged(function(value)
                AdminFlags["Admin" .. flag] = value
            end)
        end
    end

    if Options and Options.ReloadSpeed then
        AdminFlags["AdminReloadSpeed"] = Options.ReloadSpeed.Value
        Options.ReloadSpeed:OnChanged(function(value)
            AdminFlags["AdminReloadSpeed"] = value
        end)
    end

    -- ============================================================================
    -- Enforcement (client-side)
    -- ============================================================================
    local function matchesKeyword(name, keywords)
        local lowerName = string.lower(name)
        for _, keyword in ipairs(keywords) do
            if string.find(lowerName, keyword, 1, true) then
                return true
            end
        end
        return false
    end

    local function getTools()
        local tools = {}
        local character = player.Character
        if character then
            for _, child in ipairs(character:GetChildren()) do
                if child:IsA("Tool") then
                    table.insert(tools, child)
                end
            end
        end
        local backpack = player:FindFirstChildOfClass("Backpack")
        if backpack then
            for _, child in ipairs(backpack:GetChildren()) do
                if child:IsA("Tool") then
                    table.insert(tools, child)
                end
            end
        end
        return tools
    end

    -- Some games keep ammo/stamina in attributes instead of ValueObjects.
    local function topUpAttributes(instance, keywords, maximum)
        for name, value in pairs(instance:GetAttributes()) do
            if type(value) == "number" and matchesKeyword(name, keywords) and value ~= maximum then
                instance:SetAttribute(name, maximum)
            end
        end
    end

    local function topUpAmmo()
        local character = player.Character
        if not character then
            return
        end

        for _, tool in ipairs(getTools()) do
            if tool:IsA("Tool") then
                topUpAttributes(tool, AMMO_KEYWORDS, CONFIG.AmmoMax)
                for _, item in ipairs(tool:GetDescendants()) do
                    if (item:IsA("IntValue") or item:IsA("NumberValue")) and matchesKeyword(item.Name, AMMO_KEYWORDS) then
                        item.Value = CONFIG.AmmoMax
                    end
                end
            end
        end
    end

    local function topUpStamina()
        local character = player.Character

        local function getStaminaTargetMax(container, fallback)
            if not container then return fallback end
            local ok, attrs = pcall(function() return container:GetAttributes() end)
            if ok and attrs then
                for k, v in pairs(attrs) do
                    if type(v) == "number" and v > 0 then
                        local kl = string.lower(k)
                        if kl:find("max", 1, true) and matchesKeyword(kl, STAMINA_KEYWORDS) then
                            return v
                        end
                    end
                end
            end
            for _, child in ipairs(container:GetChildren()) do
                if child:IsA("IntValue") or child:IsA("NumberValue") then
                    local kl = string.lower(child.Name)
                    if kl:find("max", 1, true) and matchesKeyword(kl, STAMINA_KEYWORDS) and child.Value > 0 then
                        return child.Value
                    end
                end
            end
            return fallback
        end

        local targetMax = getStaminaTargetMax(character, getStaminaTargetMax(player, CONFIG.StaminaMax))

        local function fillContainer(container, recursive)
            if not container then return end
            local ok, list = pcall(function()
                return recursive and container:GetDescendants() or container:GetChildren()
            end)
            if ok and list then
                for _, item in ipairs(list) do
                    if (item:IsA("IntValue") or item:IsA("NumberValue")) then
                        local nl = string.lower(item.Name)
                        if not nl:find("max", 1, true) and matchesKeyword(nl, STAMINA_KEYWORDS) and item.Value < targetMax then
                            item.Value = targetMax
                        end
                    end
                end
            end
            topUpAttributes(container, STAMINA_KEYWORDS, targetMax)
        end

        fillContainer(character, true)
        fillContainer(character and character:FindFirstChildOfClass("Humanoid"), false)
        fillContainer(player, true)
        fillContainer(player:FindFirstChildOfClass("PlayerGui"), true)
    end

    -- ============================================================================
    -- Scanner: prints the real names this place uses, so the keywords above can be
    -- replaced with exact ones. Reached from the Scan button in the Combat tab.
    -- ============================================================================
    function scanForNames()
        print("[Melancholy] ---- scan start ----")
        print(string.format("[Melancholy] game=%s place=%s user=%s", gameName, placeName, userName))

        local function report(label, instance)
            local values, attributes = {}, {}
            for _, item in ipairs(instance:GetDescendants()) do
                if item:IsA("IntValue") or item:IsA("NumberValue") or item:IsA("StringValue") then
                    table.insert(values, string.format("%s=%s", item.Name, tostring(item.Value)))
                end
            end
            for name, value in pairs(instance:GetAttributes()) do
                table.insert(attributes, string.format("%s=%s", name, tostring(value)))
            end
            print(string.format("[Melancholy] %s %s", label, instance:GetFullName()))
            if #values > 0 then
                print("[Melancholy]   values: " .. table.concat(values, ", "))
            end
            if #attributes > 0 then
                print("[Melancholy]   attributes: " .. table.concat(attributes, ", "))
            end
        end

        local character = player.Character
        if character then
            report("character", character)
        end

        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
        if animator then
            local tracks = {}
            for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                table.insert(tracks, string.format("%s (speed %.2f)", track.Name, track.Speed))
            end
            print(string.format("[Melancholy] playing animations: %s", #tracks > 0 and table.concat(tracks, ", ") or "none"))
        end

        local backpack = player:FindFirstChildOfClass("Backpack")
        if backpack then
            for _, tool in ipairs(backpack:GetChildren()) do
                if tool:IsA("Tool") then
                    report("backpack tool", tool)
                end
            end
        end

        if character then
            for _, tool in ipairs(character:GetChildren()) do
                if tool:IsA("Tool") then
                    report("held tool", tool)
                end
            end
        end

        local hits = {}
        local success, descendants = pcall(function()
            return game:GetService("ReplicatedStorage"):GetDescendants()
        end)
        if success then
            for _, item in ipairs(descendants) do
                if matchesKeyword(item.Name, WEAPON_KEYWORDS) then
                    table.insert(hits, item:GetFullName() .. " (" .. item.ClassName .. ")")
                end
            end
        end
        print(string.format("[Melancholy] ReplicatedStorage weapon-ish matches: %d", #hits))
        for index = 1, math.min(#hits, 25) do
            print("[Melancholy]   " .. hits[index])
        end
        print("[Melancholy] ---- scan end ----")
    end

    local function speedUpReloads()
        local speed = (Options and Options.ReloadSpeed and Options.ReloadSpeed.Value) or 1.5
        local function boostAnimator(animator)
            if not animator then return end
            local ok, tracks = pcall(function() return animator:GetPlayingAnimationTracks() end)
            if not ok or not tracks then return end
            for _, track in ipairs(tracks) do
                local nl = string.lower(track.Name or "")
                if string.find(nl, "reload", 1, true) or string.find(nl, "rel_", 1, true) or nl == "rel" then
                    pcall(function() track:AdjustSpeed(speed) end)
                end
            end
        end

        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if humanoid then
            boostAnimator(humanoid:FindFirstChildOfClass("Animator"))
        end
        local cam = workspace.CurrentCamera
        if cam then
            for _, desc in ipairs(cam:GetDescendants()) do
                if desc:IsA("Animator") then
                    boostAnimator(desc)
                end
            end
        end
    end

    local SavedRecoilValues = setmetatable({}, { __mode = "k" })
    local SavedRecoilAttributes = setmetatable({}, { __mode = "k" })
    local SavedRecoilTables = setmetatable({}, { __mode = "k" })
    local RecoilHookInstalled = false
    local RecoilOldNewIndex = nil

    local function isWeaponScriptForRecoil(scriptInst)
        if not scriptInst then return true end
        local nameLower = string.lower(scriptInst.Name or "")
        if string.find(nameLower, "camera", 1, true)
            or string.find(nameLower, "popper", 1, true)
            or string.find(nameLower, "control", 1, true)
            or string.find(nameLower, "freecam", 1, true)
        then
            return false
        end
        return true
    end

    local function installNoRecoilHook()
        if RecoilHookInstalled then return end
        if type(hookmetamethod) ~= "function" or type(checkcaller) ~= "function" then return end
        local ok, oldNewIndex = pcall(function()
            return hookmetamethod(game, "__newindex", function(self, key, value)
                if not checkcaller()
                    and Toggles and Toggles.NoRecoil and Toggles.NoRecoil.Value
                    and not FreecamActive
                    and (key == "CFrame" or key == "CoordinateFrame")
                    and typeof(self) == "Instance"
                    and self:IsA("Camera")
                then
                    local calling = getcallingscript and getcallingscript()
                    if isWeaponScriptForRecoil(calling) then
                        return
                    end
                end
                return RecoilOldNewIndex(self, key, value)
            end)
        end)
        if ok and type(oldNewIndex) == "function" then
            RecoilOldNewIndex = oldNewIndex
            RecoilHookInstalled = true
        end
    end

    local function zeroRecoilTable(tbl, depth)
        if type(tbl) ~= "table" or (depth or 0) > 2 then return end
        for k, v in pairs(tbl) do
            if type(k) == "string" and matchesKeyword(k, RECOIL_KEYWORDS) then
                if type(v) == "number" and v ~= 0 then
                    if not SavedRecoilTables[tbl] then SavedRecoilTables[tbl] = {} end
                    if SavedRecoilTables[tbl][k] == nil then SavedRecoilTables[tbl][k] = v end
                    tbl[k] = 0
                elseif type(v) == "table" then
                    zeroRecoilTable(v, (depth or 0) + 1)
                end
            elseif type(v) == "table" and type(k) == "string" then
                local kl = string.lower(k)
                if string.find(kl, "recoil", 1, true) or string.find(kl, "cam", 1, true) then
                    zeroRecoilTable(v, (depth or 0) + 1)
                end
            end
        end
    end

    local function applyNoRecoil()
        installNoRecoilHook()
        for _, tool in ipairs(getTools()) do
            if tool:IsA("Tool") then
                if not SavedRecoilAttributes[tool] then SavedRecoilAttributes[tool] = {} end
                for name, value in pairs(tool:GetAttributes()) do
                    if type(value) == "number" and value ~= 0 and matchesKeyword(name, RECOIL_KEYWORDS) then
                        if SavedRecoilAttributes[tool][name] == nil then
                            SavedRecoilAttributes[tool][name] = value
                        end
                        tool:SetAttribute(name, 0)
                    end
                end
                for _, item in ipairs(tool:GetDescendants()) do
                    if (item:IsA("NumberValue") or item:IsA("IntValue")) and matchesKeyword(item.Name, RECOIL_KEYWORDS) then
                        if item.Value ~= 0 then
                            if SavedRecoilValues[item] == nil then SavedRecoilValues[item] = item.Value end
                            item.Value = 0
                        end
                    elseif item:IsA("Configuration") or item:IsA("Folder") then
                        if not SavedRecoilAttributes[item] then SavedRecoilAttributes[item] = {} end
                        for name, value in pairs(item:GetAttributes()) do
                            if type(value) == "number" and value ~= 0 and matchesKeyword(name, RECOIL_KEYWORDS) then
                                if SavedRecoilAttributes[item][name] == nil then
                                    SavedRecoilAttributes[item][name] = value
                                end
                                item:SetAttribute(name, 0)
                            end
                        end
                    elseif item:IsA("ModuleScript") then
                        local ok, modTbl = pcall(require, item)
                        if ok and type(modTbl) == "table" then
                            zeroRecoilTable(modTbl, 0)
                        end
                    end
                end
            end
        end
    end

    local function restoreNoRecoil()
        for item, val in pairs(SavedRecoilValues) do
            pcall(function()
                if item and item.Parent then item.Value = val end
            end)
        end
        table.clear(SavedRecoilValues)
        for inst, attrs in pairs(SavedRecoilAttributes) do
            pcall(function()
                if inst and inst.Parent then
                    for name, val in pairs(attrs) do
                        inst:SetAttribute(name, val)
                    end
                end
            end)
        end
        table.clear(SavedRecoilAttributes)
        for tbl, keys in pairs(SavedRecoilTables) do
            for k, val in pairs(keys) do
                tbl[k] = val
            end
        end
        table.clear(SavedRecoilTables)
    end

    if Toggles and Toggles.NoRecoil then
        Toggles.NoRecoil:OnChanged(function(enabled)
            if enabled then
                applyNoRecoil()
            else
                restoreNoRecoil()
            end
        end)
    end

    local accumulator = 0
    local staminaAccum = 0
    local heartbeat = RunService.Heartbeat:Connect(function(deltaTime)
        staminaAccum = staminaAccum + deltaTime
        if staminaAccum >= 0.05 then
            staminaAccum = 0
            if Toggles.InfiniteStamina and Toggles.InfiniteStamina.Value then
                topUpStamina()
            end
            if Toggles.FastReload and Toggles.FastReload.Value then
                speedUpReloads()
            end
        end

        accumulator = accumulator + deltaTime
        if accumulator < CONFIG.Interval then
            return
        end
        accumulator = 0

        if Toggles.InfiniteAmmo and Toggles.InfiniteAmmo.Value then
            topUpAmmo()
        end
        if Toggles.NoRecoil and Toggles.NoRecoil.Value then
            applyNoRecoil()
        end
    end)

    -- Visuals: overlay (deferred / unused placeholder kept nil)
    local overlayGui = nil

    local renderConnection = nil

    -- ============================================================================
    -- Window extras
    -- ============================================================================
    Library:SetWatermarkVisibility(true)

    local watermarkPlayerName = (LocalPlayer and LocalPlayer.Name) or "Player"
    local watermarkLastUpdate = 0
    local watermarkFrameCount = 0
    local watermarkFps = 60
    local watermarkPing = 0

    local function updateWatermarkDisplay()
        local text = string.format("Melancholy | %s | %d FPS | %d ms", watermarkPlayerName, watermarkFps, watermarkPing)
        Library:SetWatermark(text)
    end

    updateWatermarkDisplay()

    local watermarkAlive = true
    Library:OnUnload(function()
        watermarkAlive = false
    end)

    task.spawn(function()
        -- Update watermark every 0.5 s — no need to run at 60 fps
        local frameCount = 0
        local lastTime   = tick()
        -- Count frames via a lightweight RenderStepped connection
        local frameConn = RunService.RenderStepped:Connect(function() frameCount = frameCount + 1 end)
        while watermarkAlive and Library.ScreenGui and Library.ScreenGui.Parent do
            task.wait(0.5)
            local now = tick()
            local dt  = now - lastTime
            watermarkFps  = math.floor(frameCount / math.max(0.001, dt))
            frameCount    = 0
            lastTime      = now
            pcall(function() watermarkPing = math.floor(LocalPlayer:GetNetworkPing() * 1000) end)
            updateWatermarkDisplay()
        end
        frameConn:Disconnect()
    end)

    -- Left Column: Visual Settings & Menu
    local VisualBox = Tabs.Settings:AddLeftGroupbox("Visual Settings")
    VisualBox:AddLabel("Ambient Color"):AddColorPicker("AmbientColor", {
        Default = Color3.fromRGB(255, 255, 255),
        Title = "Ambient Color",
        Callback = function(v)
            pcall(function() game:GetService("Lighting").Ambient = v end)
        end
    })

    local MenuBox = Tabs.Settings:AddLeftGroupbox("Menu")
    MenuBox:AddButton({
        Text = "Unload Script",
        Func = function()
            Library:Unload()
        end,
        DoubleClick = false,
        Tooltip = "Unload script",
    })

    MenuBox:AddLabel("Menu Keybind"):AddKeyPicker("MenuKeybind", {
        Default = "End",
        SyncToggleState = false,
        Mode = "Toggle",
        Text = "Menu Keybind",
    })

    -- Right Column: Information
    local SettingsInfoBox = Tabs.Settings:AddRightGroupbox("Information")
    local detectedExecName = "Unknown"
    pcall(function()
        if type(identifyexecutor) == "function" then
            local n = identifyexecutor()
            if type(n) == "string" and #n > 0 then detectedExecName = n end
        elseif type(getexecutorname) == "function" then
            local n = getexecutorname()
            if type(n) == "string" and #n > 0 then detectedExecName = n end
        elseif RunService:IsStudio() then
            detectedExecName = "Roblox Studio"
        end
    end)
    local execIsWorking = (detectedExecName ~= "Unknown" and detectedExecName ~= "Roblox Studio")
    SettingsInfoBox:AddLabel(isBreakout and "Melancholy | Breakout" or (CONFIG.Title or "Street Life Remastered"))
    SettingsInfoBox:AddLabel("Executor: " .. detectedExecName)
    SettingsInfoBox:AddLabel("Status: " .. (execIsWorking and "Working" or "Limited"))
    SettingsInfoBox:AddLabel("Game: " .. (GameName or (isBreakout and "Breakout" or gameName) or "Street Life Remastered"))
    SettingsInfoBox:AddLabel("Operator: " .. (OperatorName or userName or "Operator"))

    -- Linoria ThemeManager & SaveManager (creates Themes on Left, Configuration on Right)
    local initOk, initErr = pcall(function()
        if ThemeManager then
            ThemeManager:SetLibrary(Library)
            ThemeManager:SetFolder(isBreakout and "Melancholy/breakout" or "StreetLife")
        end
        if SaveManager then
            SaveManager:SetLibrary(Library)
            SaveManager:SetFolder(isBreakout and "Melancholy/breakout/configs" or "StreetLife/configs")
            SaveManager:SetIgnoreIndexes({
                "MenuKeybind", "SilentAimTog", "WallbangTog", "NoRecoil",
                "InfiniteAmmo", "InfiniteStamina", "FastReload", "SpeedHack",
            })
            SaveManager:BuildConfigSection(Tabs.Settings)
        end
        if ThemeManager then
            ThemeManager:ApplyToTab(Tabs.Settings)
        end
        if SaveManager then
            task.defer(function()
                pcall(function() SaveManager:LoadAutoloadConfig() end)
            end)
        end
    end)
    if not initOk and DEBUG then
        warn("[Melancholy] Settings Tab addon init error: " .. tostring(initErr))
    end

    local MenuKeybindOption = Options and Options.MenuKeybind
    Library.ToggleKeybind = MenuKeybindOption

    local FullScriptUnload = nil

    local toggleInputConn = UserInputService.InputBegan:Connect(function(input)
        local key = Options and Options.MenuKeybind and Options.MenuKeybind.Value
        if key and input.KeyCode and input.KeyCode.Name == key then
            Library:Toggle()
        end
    end)

    Library:OnUnload(function()
        if toggleInputConn then
            pcall(function() toggleInputConn:Disconnect() end)
            toggleInputConn = nil
        end
        if heartbeat then
            heartbeat:Disconnect()
            heartbeat = nil
        end
        if renderConnection then
            renderConnection:Disconnect()
            renderConnection = nil
        end
        if overlayGui then
            overlayGui:Destroy()
            overlayGui = nil
        end
        if FullScriptUnload then
            pcall(FullScriptUnload)
        end
    end)

    trace(string.format("ready (build %s) - press RightShift to toggle", CONFIG.Build))
    --[[
        =============================================================================
        STORM.EXE | COMBAT & ESP SOURCE REFERENCE
        Extracted verbatim from storm_tactical_suite.lua.

        This is a source reference, not a standalone executor build. The feature
        implementations are complete, but the file still expects the Linoria window,
        Tabs table, startup, and cleanup sections from storm_tactical_suite.lua.

        Included:
        • Shared services, globals, config, math/drawing helpers
        • Silent Aim
        • FOV circle
        • Gun chams, bullet tracers, rapid fire
        • Player FOV changer and arm chams
        • Full player/resource/crate ESP and scanners
        • Runtime render calls for the included features
        • Combat, Visuals, Gun Mods, and Player UI callbacks

        Menu/UI tabs themselves are defined in the main script.
        =============================================================================
    ]]

    ;(function()
    -- =========================================================================
    -- SHARED SERVICES & GLOBALS
    -- =========================================================================
    -- =========================================================================
    -- SERVICES
    -- =========================================================================
    local Players             = game:GetService("Players")
    local Workspace           = game:GetService("Workspace")
    local RunService          = game:GetService("RunService")
    local UserInputService    = game:GetService("UserInputService")
    local TweenService        = game:GetService("TweenService")
    local CoreGui             = game:GetService("CoreGui")
    local Lighting            = game:GetService("Lighting")
    local MarketplaceService  = game:GetService("MarketplaceService")

    -- Safe LocalPlayer resolver
    local LocalPlayer = Players.LocalPlayer
    if not LocalPlayer then
        local t0 = tick()
        repeat task.wait(0.05); LocalPlayer = Players.LocalPlayer
        until LocalPlayer or (tick() - t0 >= 3)
    end

    local Camera = Workspace.CurrentCamera or Workspace:FindFirstChildOfClass("Camera")

    -- Reuse GameName resolved at startup (avoids a third network round-trip)
    local GameName = GameName or "Street Life Remastered"

    local OperatorName = LocalPlayer and LocalPlayer.Name or "Operator"

    -- Lifetime & Cleanup Registry
    local ScriptRunning     = true
    local ScriptConnections = {}
    local CreatedInstances  = {}
    local ESPObjects        = {}
    local VisiblePartCache  = {}
    local FolderConnections = {}
    local FOVTracers        = {}

    local function TrackInstance(inst)
        if inst then table.insert(CreatedInstances, inst) end
        return inst
    end

    local function RegisterConnection(conn)
        if conn then table.insert(ScriptConnections, conn) end
        return conn
    end

    local function getSafeUIParent()
        if typeof(gethui) == "function" then
            local ok, r = pcall(gethui)
            if ok and r then return r end
        end
        if typeof(get_hidden_gui) == "function" then
            local ok, r = pcall(get_hidden_gui)
            if ok and r then return r end
        end

        return LocalPlayer and (LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 5))
    end


    -- =========================================================================
    -- CONFIGURATION
    -- =========================================================================
    -- =========================================================================
    -- 2. CONFIGURATION (ALL OFF BY DEFAULT)
    -- =========================================================================
    local Config = {
        -- Combat
        Combat = {
            FOV             = 120,
            ShowFOV         = false,
            FOVColor        = Color3.fromRGB(255, 255, 255),
            Wallbang        = false,
            WallbangPenetration = 10,
            WallbangNPCs    = false,

            SilentAim = {
                Enabled         = false,
                Method          = "Camera", -- "Camera", "Raycast"
                TargetPart      = "Head",
                VisibilityCheck = false,
                Prediction      = 0.12,
                IgnoreTeammates = false,
                TargetNPCs      = false,
                TracerColor     = Color3.fromRGB(255, 65, 90),
            },

            Aimlock = {
                Enabled         = false,
                Method          = "Camera", -- "Camera", "Mouse"
                AimKey          = "Right Mouse", -- "Right Mouse", "Left Mouse", "Always", "Custom Key"
                BindKey         = "Q",
                TargetPart      = "Head",
                FOV             = 120,
                ShowFOV         = false,
                FOVColor        = Color3.fromRGB(255, 255, 255),
                Sticky          = false,
                Smooth          = false,
                Smoothness      = 5,
                Prediction      = 0.10,
                VisibilityCheck = false,
                IgnoreTeammates = false,
                TargetNPCs      = false,
            },
        },

        -- Visuals & ESP (each display option is independent)
        ESP = {
            BoxType             = "2D Box", -- Options: "2D Box", "Corner Box"
            ShowBoxes           = false,
            ShowNames           = false,
            ShowDistance        = false,
            ShowTracers         = false,
            ShowHealth          = false,
            ShowChams           = false,
            ShowScavs           = false,
            ChamsTransparency   = 0.65,
            MaxDistance         = 3000,
            TracerOrigin        = "Bottom",
            OutlineTransparency = 0.0,
            Colors = {
                Tracer       = Color3.fromRGB(255, 255, 255),
                Player       = Color3.fromRGB(255, 65, 65),
                Scav         = Color3.fromRGB(255, 175, 65),
                PlayerBox    = Color3.fromRGB(255, 255, 255),
                PlayerName   = Color3.fromRGB(255, 255, 255),
                PlayerTracer = Color3.fromRGB(255, 255, 255),
                Distance     = Color3.fromRGB(225, 225, 225),
                Health       = Color3.fromRGB(0, 255, 0),
                Chams        = Color3.fromRGB(168, 85, 247),
                Skeleton     = Color3.fromRGB(255, 255, 255),
                HeadDot      = Color3.fromRGB(255, 255, 255),
                LookPosition = Color3.fromRGB(255, 65, 90),
                LookRay      = Color3.fromRGB(255, 65, 90),
                Crate        = Color3.fromRGB(0, 200, 255),
                Sulfur       = Color3.fromRGB(255, 230, 70),
                Metal        = Color3.fromRGB(120, 200, 255),
                Stone        = Color3.fromRGB(210, 210, 210),
                Other        = Color3.fromRGB(200, 200, 200),
            }
        },

        PlayerESP = {
            ShowHealth          = false,
            ShowTracers         = false,
            ShowHeldItem        = false,
            ShowSkeleton        = false,
            ShowHeadDot         = false,
            ShowLookPosition    = false,
            ShowLookRay         = false,
            ShowAvatar          = false,
            ShowInventoryViewer = false,
            MaxDistance         = 2000,
        },

        -- FUST Resource ESP (Sulfur, Metal, Stone)
        Resources = {
            Sulfur       = false,
            Metal        = false,
            Stone        = false,
            ShowTracers  = false,
            MaxDistance  = 1000,
        },

        -- FUST Crate & Loot ESP
        FUSTCrates = {
            SupplyDrop    = false,
            WeaponCrate   = false,
            MilitaryCrate = false,
            MedicalCrate  = false,
            ToolCrate     = false,
            LootBox       = false,
            Chest         = false,
            OtherCrate    = false,
            MaxDistance   = 3000,
        },

        -- Gun Mods
        GunMods = {
            GunChams             = false,
            GunChamsColor        = Color3.fromRGB(168, 85, 247),
            GunChamsTransparency = 0.35,
            BulletTracers        = false,
            BulletTracerColor    = Color3.fromRGB(255, 65, 90),
            TracerDuration       = 0.9,
            TracerStyle          = "Classic", -- Classic, Laser, Beam, Lightning
            RapidFire            = false,
            RapidFireBoost       = 10, -- 1% to 15% Max
        },

        -- Player Mods: Custom FOV + Arm Chams
        PlayerMods = {
            FOVChanger           = false,
            FOVValue             = 70,
            ArmChams             = false,
            ArmChamsColor        = Color3.fromRGB(0, 200, 255),
            ArmChamsTransparency = 0.4,
        },

        -- Freecam
        Freecam = {
            Enabled         = false,
            Speed           = 1.0,
            FreezeCharacter = true,
            MouseLook       = true,
            Sensitivity     = 0.003,
            Keybind         = "C",
            MouseShortcut   = "None",
        },

        -- Safe Movement (Max +3 Boost)
        Movement = {
            SpeedHack  = false,
            SpeedBoost = 1.0, -- Range: 0 to 3
        },

        -- World & Visual Effects
        Visual = {
            Fullbright        = false,
            Brightness        = 2,
            Ambient           = Color3.fromRGB(255, 255, 255),
            RemoveFog         = false,
            NoShadows         = false,
            CustomTime        = false,
            TimeOfDay         = 14,
            CustomAmbient     = false,
            AmbientColor      = Color3.fromRGB(255, 255, 255),
            RemovePostEffects = false,
            RemoveGrass       = false,
        },

        -- Misc
        Misc = {
            AntiAFK             = false,
            PlayerNotifications = false,
            AutoSprint          = false,
            NoFallDamage        = false,
            RemoveGrass         = false,
            RespawnKeybind      = "None",
        },

        -- Universal Keybinds Map
        Keybinds = {
            Menu        = "End",
            Freecam     = "C",
            Respawn     = "None",
        }
    }

    -- =========================================================================
    -- CAMERA / MOVEMENT DEFAULTS
    -- =========================================================================
    local DefaultWalkSpeed = 16
    local DefaultCameraFOV = 70
    pcall(function()
        local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if hum then DefaultWalkSpeed = hum.WalkSpeed end
        if Camera then DefaultCameraFOV = Camera.FieldOfView end
    end)

    -- =========================================================================
    -- KEY DISPATCHER, DRAWING BACKEND & 3D MATH
    -- =========================================================================
    -- =========================================================================
    -- 3. UNIVERSAL KEY DISPATCHER
    -- =========================================================================
    local MouseBindNames = {
        MouseButton1 = "MB1",
        MouseButton2 = "MB2",
        MouseButton3 = "MB3",
        MouseButton4 = "MB4",
        MouseButton5 = "MB5",
    }

    local function MatchesBind(input, keyName)
        if not keyName or keyName == "None" or keyName == "" then return false end

        -- Check keyboard key
        if input.KeyCode and input.KeyCode.Name == keyName then return true end
        if keyName == "End" and input.KeyCode == Enum.KeyCode.End then return true end
        if keyName == "RightShift" and input.KeyCode == Enum.KeyCode.RightShift then return true end

        -- Match by enum name; some executors do not expose MouseButton4/5.
        local typeName = input.UserInputType and input.UserInputType.Name
        if typeName == keyName then return true end
        if typeName and MouseBindNames[typeName] == keyName then return true end

        return false
    end

    local function DoRespawn()
        pcall(function()
            if LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid") then
                LocalPlayer.Character:FindFirstChildOfClass("Humanoid").Health = 0
            end
        end)
    end

    -- =========================================================================
    -- 4. DRAWING & 3D MATH UTILITIES
    -- =========================================================================
    local GuiDrawingBackend = { Container = nil }
    local GuiDrawingFonts = {
        [0] = Enum.Font.Code,
        [1] = Enum.Font.Gotham,
        [2] = Enum.Font.GothamMedium,
        [3] = Enum.Font.Code,
    }

    local function EnsureGuiDrawingContainer()
        if GuiDrawingBackend.Container and GuiDrawingBackend.Container.Parent then
            return GuiDrawingBackend.Container
        end

        local function buildScreenGui(parent)
            local gui = Instance.new("ScreenGui")
            gui.Name = "RobloxDrawGui_" .. tostring(math.random(100000, 999999))
            gui.ResetOnSpawn = false
            gui.IgnoreGuiInset = true
            gui.DisplayOrder = 2147483647
            gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
            pcall(function()
                if typeof(protectgui) == "function" then
                    protectgui(gui)
                elseif typeof(protect_gui) == "function" then
                    protect_gui(gui)
                elseif syn and syn.protect_gui then
                    syn.protect_gui(gui)
                end
            end)
            gui.Parent = parent
            return gui
        end

        local parent = getSafeUIParent()
        local ok, screen = false, nil
        if parent then
            ok, screen = pcall(buildScreenGui, parent)
        end

        -- CoreGui is protected on some executors. Retry under PlayerGui so the
        -- fallback renderer still has a valid surface.
        if not ok or not screen then
            local playerGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
            if playerGui and playerGui ~= parent then
                ok, screen = pcall(buildScreenGui, playerGui)
            end
        end

        if not ok or not screen then return nil end
        GuiDrawingBackend.Container = screen
        return screen
    end

    local function ApplyGuiDrawing(self)
        if not self or not self._inst or self._removed then return end

        local p = self._props
        local inst = self._inst
        inst.Visible = p.Visible == true
        if not inst.Visible then return end

        local color = p.Color or Color3.new(1, 1, 1)
        local opacity = math.clamp(p.Transparency == nil and 1 or p.Transparency, 0, 1)

        if self._kind == "Text" then
            local pos = p.Position or Vector2.new(0, 0)
            inst.Text = tostring(p.Text or "")
            inst.TextSize = math.max(1, type(p.Size) == "number" and p.Size or 13)
            inst.TextColor3 = color
            inst.TextTransparency = 1 - opacity
            inst.Font = GuiDrawingFonts[p.Font] or Enum.Font.Code
            inst.TextStrokeTransparency = p.Outline and 0 or 1
            inst.TextStrokeColor3 = Color3.new(0, 0, 0)
            inst.TextXAlignment = p.Center and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
            inst.AnchorPoint = p.Center and Vector2.new(0.5, 0.5) or Vector2.new(0, 0)
            inst.Position = UDim2.fromOffset(pos.X, pos.Y)
            inst.Visible = p.Visible == true
            return
        end

        if self._kind == "Line" then
            local from = p.From or Vector2.new(0, 0)
            local to = p.To or Vector2.new(0, 0)
            local delta = to - from
            local length = delta.Magnitude

            inst.AnchorPoint = Vector2.new(0.5, 0.5)
            inst.Position = UDim2.fromOffset((from.X + to.X) / 2, (from.Y + to.Y) / 2)
            inst.Size = UDim2.fromOffset(math.max(length, 1), math.max(math.round(p.Thickness or 1), 1))
            inst.Rotation = math.deg(math.atan2(delta.Y, delta.X))
            inst.BackgroundColor3 = color
            inst.BackgroundTransparency = 1 - opacity
            inst.ZIndex = p.ZIndex or 15
            if self._stroke then self._stroke.Enabled = false end
            return
        end

        if self._kind == "Image" then
            local pos = p.Position or Vector2.new(0, 0)
            local size = p.Size or Vector2.new(0, 0)
            inst.Position = UDim2.fromOffset(pos.X, pos.Y)
            inst.Size = UDim2.fromOffset(math.max(size.X, 1), math.max(size.Y, 1))
            inst.Image = tostring(p.Data or "")
            inst.ImageColor3 = color
            inst.ImageTransparency = 1 - opacity
            inst.BackgroundTransparency = 1
            inst.ZIndex = p.ZIndex or 10
            if self._stroke then
                self._stroke.Color = color
                self._stroke.Transparency = 1 - opacity
                self._stroke.Enabled = p.Outline ~= false
            end
            return
        end

        local pos = p.Position or Vector2.new(0, 0)
        local size = p.Size or Vector2.new(0, 0)
        if self._kind == "Circle" then
            local radius = math.max(p.Radius or 0, 0)
            pos = pos - Vector2.new(radius, radius)
            size = Vector2.new(radius * 2, radius * 2)
        end

        inst.Position = UDim2.fromOffset(pos.X, pos.Y)
        inst.Size = UDim2.fromOffset(math.max(size.X, 1), math.max(size.Y, 1))
        inst.BackgroundColor3 = color
        if p.ZIndex then inst.ZIndex = p.ZIndex end

        local filled = p.Filled == true
        inst.BackgroundTransparency = filled and (1 - opacity) or 1

        if self._stroke then
            self._stroke.Enabled = not filled
            self._stroke.Color = color
            self._stroke.Thickness = math.max(p.Thickness or 1, 0.5)
            self._stroke.Transparency = 1 - opacity
        end
    end

    local GuiDrawingMeta = {
        __index = function(self, key)
            if key == "Remove" then
                return function(object)
                    if object._removed then return end
                    object._removed = true
                    if object._inst then pcall(function() object._inst:Destroy() end) end
                end
            end
            return self._props[key]
        end,
        __newindex = function(self, key, value)
            if key:sub(1, 1) == "_" then
                rawset(self, key, value)
                return
            end
            self._props[key] = value
            ApplyGuiDrawing(self)
        end,
    }

    local function CreateGuiDrawing(dtype, props)
        local container = EnsureGuiDrawingContainer()
        if not container then return nil end

        local defaults = {
            Visible = false,
            Color = Color3.new(1, 1, 1),
            Transparency = 1,
            Thickness = 1,
            Filled = false,
            Position = Vector2.new(0, 0),
            Size = Vector2.new(0, 0),
            Radius = 0,
            From = Vector2.new(0, 0),
            To = Vector2.new(0, 0),
            Text = "",
            Data = "",
            Center = false,
            Outline = false,
            Font = 0,
            ZIndex = (dtype == "Text" and 10 or (dtype == "Image" and 11 or 6)),
        }

        local inst
        local stroke

        if dtype == "Text" then
            inst = Instance.new("TextLabel")
            inst.Active = false
            inst.Selectable = false
            inst.BackgroundTransparency = 1
            inst.BorderSizePixel = 0
            inst.Size = UDim2.fromOffset(240, 20)
            inst.TextWrapped = false
            inst.TextXAlignment = Enum.TextXAlignment.Left
            inst.TextYAlignment = Enum.TextYAlignment.Center
            inst.TextStrokeTransparency = 1
            inst.TextStrokeColor3 = Color3.new(0, 0, 0)
            inst.ZIndex = (props and props.ZIndex) or 10
            inst.Visible = false
            inst.Parent = container
        elseif dtype == "Image" then
            inst = Instance.new("ImageLabel")
            inst.Active = false
            inst.Selectable = false
            inst.BackgroundTransparency = 1
            inst.BorderSizePixel = 0
            inst.ZIndex = (props and props.ZIndex) or 11
            inst.Visible = false

            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 3)
            corner.Parent = inst

            stroke = Instance.new("UIStroke")
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.Thickness = 1
            stroke.Color = Color3.fromRGB(40, 40, 40)
            stroke.Enabled = true
            stroke.Parent = inst

            inst.Parent = container
        else
            inst = Instance.new("Frame")
            inst.Active = false
            inst.Selectable = false
            inst.BorderSizePixel = 0
            inst.BackgroundTransparency = 1
            inst.ZIndex = (props and props.ZIndex) or 6
            inst.Visible = false

            stroke = Instance.new("UIStroke")
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.LineJoinMode = Enum.LineJoinMode.Round
            stroke.Thickness = 1
            stroke.Enabled = true
            stroke.Parent = inst

            if dtype == "Circle" then
                local corner = Instance.new("UICorner")
                corner.CornerRadius = UDim.new(1, 0)
                corner.Parent = inst
            end

            inst.Parent = container
        end

        local drawing = setmetatable({
            _kind = dtype,
            _props = defaults,
            _inst = inst,
            _stroke = stroke,
        }, GuiDrawingMeta)

        ApplyGuiDrawing(drawing)
        for property, value in pairs(props or {}) do
            drawing[property] = value
        end

        return drawing
    end

    local function CleanupGuiDrawingBackend()
        if GuiDrawingBackend.Container then
            pcall(function() GuiDrawingBackend.Container:Destroy() end)
            GuiDrawingBackend.Container = nil
        end
    end

    -- Drawing factory using GUI backend in safe hidden UI container.
    -- Guarantees 100% reliable rendering of all boxes, names, distance, health, and tracers
    -- without depending on executor DirectX hooks that fail or produce blank visuals.
    local function CreateDrawing(dtype, props)
        return CreateGuiDrawing(dtype, props)
    end

    local function GetDistance(part)
        if not part then return math.huge end
        local originPos = nil
        if LocalPlayer and LocalPlayer.Character then
            local root = LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                        or LocalPlayer.Character:FindFirstChild("Head")
            if root then
                local ok, pos = pcall(function() return root.Position end)
                if ok then originPos = pos end
            end
        end
        if not originPos and Camera then
            local ok, pos = pcall(function() return Camera.CFrame.Position end)
            if ok then originPos = pos end
        end
        if not originPos then return math.huge end
        local ok, d = pcall(function() return (originPos - part.Position).Magnitude end)
        return ok and d or math.huge
    end

    local function WorldToScreen(pos)
        local ok, sp, onS = pcall(function()
            local s, o = Camera:WorldToViewportPoint(pos)
            return Vector2.new(s.X, s.Y), o
        end)
        if ok then return sp, onS end
        return Vector2.new(0, 0), false
    end

    local function getRootWorldObject(obj)
        if not obj then return nil end
        if obj:IsA("Model") then return obj end
        local parent = obj.Parent
        if parent and parent:IsA("Model") and parent ~= Workspace then
            return parent
        end
        return obj
    end

    local function getNodePart(instance)
        if not instance then return nil end
        if instance:IsA("BasePart") then return instance end
        if instance:IsA("Model") then
            local hrp = instance:FindFirstChild("HumanoidRootPart")
            if hrp then return hrp end
            if instance.PrimaryPart then return instance.PrimaryPart end
            local p = instance:FindFirstChildWhichIsA("BasePart")
            if p then return p end
            for _, desc in ipairs(instance:GetDescendants()) do
                if desc:IsA("BasePart") then return desc end
            end
        end
        return nil
    end

    -- Robust screen-space bounding box for players.
    -- Scales with distance and perspective accurately without clipping or disappearing.
    local function GetScreenBounds(instance, fallbackPart)
        if not instance then return nil end
        local hrp = instance:FindFirstChild("HumanoidRootPart") or (instance.PrimaryPart) or fallbackPart
        if not hrp then return nil end

        local cf = hrp.CFrame
        local headPos = (cf * CFrame.new(0, 2.7, 0)).Position
        local feetPos = (cf * CFrame.new(0, -3.2, 0)).Position

        local headScreen, headOn = Camera:WorldToViewportPoint(headPos)
        local feetScreen, feetOn = Camera:WorldToViewportPoint(feetPos)

        if not headOn and not feetOn then
            local centerScreen, centerOn = Camera:WorldToViewportPoint(hrp.Position)
            if not centerOn or centerScreen.Z <= 0 then return nil end
        end

        if headScreen.Z <= 0 and feetScreen.Z <= 0 then return nil end

        local h = math.abs(feetScreen.Y - headScreen.Y)
        if h < 6 then h = 6 end
        local w = h * 0.62
        local centerX = (headScreen.X + feetScreen.X) / 2
        local topY = math.min(headScreen.Y, feetScreen.Y)

        return { X = centerX - w / 2, Y = topY, W = w, H = h }
    end


    -- =========================================================================
    -- SILENT AIM & FOV CIRCLE
    -- =========================================================================
    -- =========================================================================
    -- 4b. SILENT AIM (CLIENT-SIDE MOUSE REDIRECT)
    -- =========================================================================
    local Mouse = LocalPlayer and LocalPlayer:GetMouse()
    local SilentAimHooked = false
    local SilentAimOldIndex = nil
    local SilentAimCache = { Target = nil, Expire = 0 }
    -- Separate lightweight cache for FOV visible-text indicator (no silent aim required)
    local FOVTargetCache = { Target = nil, Expire = 0, Visible = nil, VisibleExpire = 0 }

    local function GetLocalMouse()
        if Mouse then return Mouse end
        if LocalPlayer then
            local ok, resolved = pcall(function() return LocalPlayer:GetMouse() end)
            if ok and resolved then Mouse = resolved end
        end
        return Mouse
    end

    local function GetSilentAimTeamName(character)
        if not character then return nil end

        local attributeTeam = character:GetAttribute("Team")
        if type(attributeTeam) == "string" then return attributeTeam end
        if typeof(attributeTeam) == "Instance" and attributeTeam:IsA("Team") then
            return attributeTeam.Name
        end

        local teamValue = character:FindFirstChild("Team")
        if teamValue and teamValue:IsA("ValueBase") then
            local value = teamValue.Value
            if type(value) == "string" then return value end
            if typeof(value) == "Instance" and value:IsA("Team") then return value.Name end
        end

        return nil
    end

    local function IsSilentAimFriendly(character, player)
        if not character then return false end

        if player then
            if not Config.Combat.SilentAim.IgnoreTeammates or not LocalPlayer then return false end
            return player.Team ~= nil and LocalPlayer.Team ~= nil and player.Team == LocalPlayer.Team
        end

        -- Friendly NPC markers are respected even when the player team filter is off.
        if character:GetAttribute("Friendly") == true then return true end

        if not Config.Combat.SilentAim.IgnoreTeammates or not LocalPlayer then return false end

        local localTeam = LocalPlayer.Team and LocalPlayer.Team.Name or LocalPlayer:GetAttribute("Team")
        local targetTeam = GetSilentAimTeamName(character)
        if type(localTeam) == "string" and targetTeam and localTeam == targetTeam then
            return true
        end

        return false
    end

    local function IsPlayerCharacterModel(model)
        if not model then return false end

        local current = model
        while current and current ~= Workspace do
            if current:IsA("Model") and Players:GetPlayerFromCharacter(current) then return true end
            current = current.Parent
        end

        return false
    end

    local function IsSilentAimVisible(part, character, force)
        if not part or not character or not Camera then return false end
        if not force and not Config.Combat.SilentAim.VisibilityCheck then return true end

        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        local filter = { Camera }
        if LocalPlayer.Character then table.insert(filter, LocalPlayer.Character) end
        params.FilterDescendantsInstances = filter

        local origin = Camera.CFrame.Position
        local result = Workspace:Raycast(origin, part.Position - origin, params)
        if not result then return true end
        return result.Instance == part or result.Instance:IsDescendantOf(character)
    end

    local SilentAimPartOptions = {
        "Head", "Neck", "HumanoidRootPart", "UpperTorso", "LowerTorso", "Torso",
        "LeftUpperArm", "LeftLowerArm", "LeftHand",
        "RightUpperArm", "RightLowerArm", "RightHand",
        "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
        "RightUpperLeg", "RightLowerLeg", "RightFoot",
        "Random",
    }

    local function GetSilentAimParts(character)
        if not character then return {} end

        local parts = {}
        local seen = {}
        local seenParts = {}
        local names = { Config.Combat.SilentAim.TargetPart }

        for _, name in ipairs(SilentAimPartOptions) do
            if name ~= "Random" then
                table.insert(names, name)
            end
        end

        local function addPart(part)
            if part and part:IsA("BasePart") and not seenParts[part] then
                seenParts[part] = true
                table.insert(parts, part)
            end
        end

        for _, name in ipairs(names) do
            if name and name ~= "Random" and not seen[name] then
                seen[name] = true
                addPart(character:FindFirstChild(name))
            end
        end

        -- FUST and some custom rigs do not always use the standard R6/R15 body
        -- names. Include every BasePart under the character as a final fallback.
        for _, descendant in ipairs(character:GetDescendants()) do
            addPart(descendant)
        end

        return parts
    end

    local SilentAimRandom = { Character = nil, Part = nil, Expire = 0 }

    local function GetRandomSilentAimPart(character)
        if not character then return nil end

        local now = tick()
        if SilentAimRandom.Character == character
            and now < SilentAimRandom.Expire
            and SilentAimRandom.Part
            and SilentAimRandom.Part.Parent then
            local _, onScreen = WorldToScreen(SilentAimRandom.Part.Position)
            if onScreen and (IsSilentAimVisible(SilentAimRandom.Part, character) or Config.Combat.Wallbang) then
                return SilentAimRandom.Part
            end
        end

        local parts = GetSilentAimParts(character)

        for i = #parts, 2, -1 do
            local j = math.random(i)
            parts[i], parts[j] = parts[j], parts[i]
        end

        for _, part in ipairs(parts) do
            local _, onScreen = WorldToScreen(part.Position)
            if onScreen and (IsSilentAimVisible(part, character) or Config.Combat.Wallbang) then
                SilentAimRandom.Character = character
                SilentAimRandom.Part = part
                SilentAimRandom.Expire = now + 0.35
                return part
            end
        end

        SilentAimRandom.Character = nil
        SilentAimRandom.Part = nil
        SilentAimRandom.Expire = 0
        return nil
    end

    local SilentAimNPCCache = { Models = {}, Expire = 0 }

    local function GetSilentAimNPCs()
        local now = tick()
        if now < SilentAimNPCCache.Expire then
            return SilentAimNPCCache.Models
        end

        local models = {}
        local ok, descendants = pcall(function() return Workspace:GetDescendants() end)
        if not ok or not descendants then
            SilentAimNPCCache.Models = models
            SilentAimNPCCache.Expire = now + 1
            return models
        end

        for _, obj in ipairs(descendants) do
            if obj:IsA("Model") and not IsPlayerCharacterModel(obj) then
                local humanoid = obj:FindFirstChildOfClass("Humanoid")
                if humanoid and humanoid.Health > 0 then
                    table.insert(models, obj)
                end
            end
        end

        SilentAimNPCCache.Models = models
        SilentAimNPCCache.Expire = now + 1
        return models
    end

    local function FindSilentAimTarget()
        local mouse = GetLocalMouse()
        if (not Config.Combat.SilentAim.Enabled) or not mouse or not Camera then return nil end

        local aimFOV = Config.Combat.FOV
        local mousePos = UserInputService:GetMouseLocation()
        local bestPart, bestCharacter, bestPlayer, bestScore = nil, nil, nil, math.huge

        local function consider(character, player)
            if not character or not character.Parent or character == LocalPlayer.Character then return end
            if LocalPlayer.Character and character:IsDescendantOf(LocalPlayer.Character) then return end
            if not player and IsPlayerCharacterModel(character) then return end

            local humanoid = character:FindFirstChildOfClass("Humanoid")
            if not humanoid or humanoid.Health <= 0 then return end
            if IsSilentAimFriendly(character, player) then return end

            local function getCandidateScore(part)
                local screenPos, onScreen = WorldToScreen(part.Position)
                if not onScreen then return nil end
                local screenDistance = (screenPos - mousePos).Magnitude
                if screenDistance > aimFOV then return nil end
                return screenDistance
            end

            local candidatePart, candidateScore = nil, nil
            local configuredPart = Config.Combat.SilentAim.TargetPart
            if configuredPart ~= "Random" then
                local primary = character:FindFirstChild(configuredPart)
                if primary and primary:IsA("BasePart") then
                    candidateScore = getCandidateScore(primary)
                    if candidateScore then candidatePart = primary end
                end
            end

            -- The selected hit part is preferred. If it is missing, hidden, or
            -- outside the FOV, fall back to the nearest body part.
            if not candidatePart then
                for _, part in ipairs(GetSilentAimParts(character)) do
                    local score = getCandidateScore(part)
                    if score and (not candidateScore or score < candidateScore) then
                        candidatePart, candidateScore = part, score
                    end
                end
            end

            if candidatePart and candidateScore and candidateScore < bestScore then
                bestPart, bestCharacter, bestPlayer, bestScore = candidatePart, character, player, candidateScore
            end
        end

        -- Players are prioritized. NPCs are considered only when no visible player
        -- is inside the silent-aim FOV.
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer then
                consider(player.Character, player)
            end
        end

        if not bestPart and Config.Combat.SilentAim.TargetNPCs then
            for _, model in ipairs(GetSilentAimNPCs()) do
                consider(model, nil)
            end
        end

        if not bestPart then return nil end

        if Config.Combat.SilentAim.TargetPart == "Random" and bestCharacter then
            local randomPart = GetRandomSilentAimPart(bestCharacter)
            if randomPart then bestPart = randomPart end
        end

        local aimPosition = bestPart.Position
        local prediction = Config.Combat.SilentAim.Prediction or 0
        if prediction > 0 then
            local velocity = bestPart.AssemblyLinearVelocity
            if velocity and velocity.Magnitude < 1000 then
                aimPosition = aimPosition + velocity * prediction
            end
        end

        local isVisible = IsSilentAimVisible(bestPart, bestCharacter, true)

        return {
            Part = bestPart,
            Position = aimPosition,
            Character = bestCharacter,
            Player = bestPlayer,
            IsVisible = isVisible,
        }
    end

    local function GetCachedSilentAimTarget()
        if not Config.Combat.SilentAim.Enabled then return nil end

        local now = tick()
        if now < SilentAimCache.Expire then
            return SilentAimCache.Target
        end

        local ok, target = pcall(FindSilentAimTarget)
        SilentAimCache.Target = ok and target or nil
        SilentAimCache.Expire = now + 0.05
        return SilentAimCache.Target
    end

    -- ---------------------------------------------------------------------------
    -- Lightweight FOV target finder — no raycasting, just screen-distance check.
    -- Used only for the FOV visible-text indicator so the render loop stays fast.
    -- ---------------------------------------------------------------------------
    local function FindFOVTarget()
        if not Config.Combat.ShowFOV or not Camera then return nil end
        local mousePos = UserInputService:GetMouseLocation()
        local aimFOV   = Config.Combat.FOV
        local bestPart, bestCharacter, bestScore = nil, nil, math.huge
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                local char = plr.Character
                local head = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
                if head and head:IsA("BasePart") then
                    local hum = char:FindFirstChildOfClass("Humanoid")
                    if hum and hum.Health > 0 then
                        local screenPos, onScreen = WorldToScreen(head.Position)
                        if onScreen then
                            local d = (screenPos - mousePos).Magnitude
                            if d < aimFOV and d < bestScore then
                                bestPart, bestCharacter, bestScore = head, char, d
                            end
                        end
                    end
                end
            end
        end
        return bestPart and { Part = bestPart, Character = bestCharacter } or nil
    end

    -- GetCachedFOVTarget: cheap screen-distance lookup cached for 0.08s.
    -- Visibility raycast runs on a slower 0.15s cadence so it never blocks a frame.
    local function GetCachedFOVTarget()
        if not Config.Combat.ShowFOV then return nil, nil end
        local now = tick()
        if now < FOVTargetCache.Expire then
            return FOVTargetCache.Target, FOVTargetCache.Visible
        end
        local ok, t = pcall(FindFOVTarget)
        FOVTargetCache.Target  = ok and t or nil
        FOVTargetCache.Expire  = now + 0.08
        -- Update visibility on a slower cadence (0.15s) to avoid per-frame raycasts
        if FOVTargetCache.Target and now >= FOVTargetCache.VisibleExpire then
            local vis = IsSilentAimVisible(FOVTargetCache.Target.Part, FOVTargetCache.Target.Character, true)
            FOVTargetCache.Visible        = vis
            FOVTargetCache.VisibleExpire  = now + 0.15
        elseif not FOVTargetCache.Target then
            FOVTargetCache.Visible       = nil
            FOVTargetCache.VisibleExpire = 0
        end
        return FOVTargetCache.Target, FOVTargetCache.Visible
    end

    local SilentAimCameraWrappers = {}
    local SilentAimWorkspaceWrappers = {}

    -- ---------------------------------------------------------------------------
    -- Wallbang: Raycast and FindPartOnRay penetration logic
    -- ---------------------------------------------------------------------------
    local function performWallbangRaycast(origin, direction, originalParams, fallbackFn)
        local maxPenetrations = Config.Combat.WallbangPenetration or 10
        local filter = {}
        local filterType = Enum.RaycastFilterType.Exclude

        if originalParams then
            filterType = originalParams.FilterType
            local origFilter = originalParams.FilterDescendantsInstances
            if type(origFilter) == "table" then
                for _, inst in ipairs(origFilter) do
                    table.insert(filter, inst)
                end
            end
        end

        if LocalPlayer and LocalPlayer.Character then
            table.insert(filter, LocalPlayer.Character)
        end
        if Camera then
            table.insert(filter, Camera)
        end

        local callRaycast = function(p)
            if fallbackFn then
                local ok, res = pcall(fallbackFn, Workspace, origin, direction, p)
                if ok then return res end
            end
            return Workspace:Raycast(origin, direction, p)
        end

        local currentParams = RaycastParams.new()
        if originalParams then
            currentParams.IgnoreWater = originalParams.IgnoreWater
            currentParams.CollisionGroup = originalParams.CollisionGroup
            currentParams.RespectCanCollide = originalParams.RespectCanCollide
        end
        currentParams.FilterType = Enum.RaycastFilterType.Exclude
        currentParams.FilterDescendantsInstances = filter

        local firstResult = nil
        for i = 1, maxPenetrations do
            local res = callRaycast(currentParams)
            if not res then break end

            local hitPart = res.Instance
            if not hitPart then break end

            if not firstResult then
                firstResult = res
            end

            local model = hitPart:FindFirstAncestorOfClass("Model")
            local isEntity = false
            if model and (not LocalPlayer or model ~= LocalPlayer.Character) then
                local hum = model:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    local isPlayer = Players:GetPlayerFromCharacter(model) ~= nil
                    if isPlayer then
                        if not (Config.Combat.SilentAim.IgnoreTeammates and IsSilentAimFriendly(model, Players:GetPlayerFromCharacter(model))) then
                            isEntity = true
                        end
                    elseif Config.Combat.WallbangNPCs or Config.Combat.SilentAim.TargetNPCs then
                        if not IsSilentAimFriendly(model, nil) then
                            isEntity = true
                        end
                    end
                end
            end

            if isEntity then
                return res
            end

            table.insert(filter, hitPart)
            currentParams.FilterDescendantsInstances = filter
        end

        return firstResult
    end

    local function performWallbangFindPartOnRay(ray, ignoreList, terrainCellsAreCubes, ignoreWater, fallbackFn)
        local maxPenetrations = Config.Combat.WallbangPenetration or 10
        local currentIgnore = {}
        if type(ignoreList) == "table" then
            for _, inst in ipairs(ignoreList) do
                table.insert(currentIgnore, inst)
            end
        end
        if LocalPlayer and LocalPlayer.Character then
            table.insert(currentIgnore, LocalPlayer.Character)
        end
        if Camera then
            table.insert(currentIgnore, Camera)
        end

        local callFindPart = function(ign)
            if fallbackFn then
                local ok, h, p, n, m = pcall(fallbackFn, Workspace, ray, ign, terrainCellsAreCubes, ignoreWater)
                if ok then return h, p, n, m end
            end
            return Workspace:FindPartOnRayWithIgnoreList(ray, ign, terrainCellsAreCubes, ignoreWater)
        end

        local firstHit, firstPos, firstNorm, firstMat = nil, nil, nil, nil
        for i = 1, maxPenetrations do
            local hit, pos, norm, mat = callFindPart(currentIgnore)
            if not hit then break end

            if not firstHit then
                firstHit, firstPos, firstNorm, firstMat = hit, pos, norm, mat
            end

            local model = hit:FindFirstAncestorOfClass("Model")
            local isEntity = false
            if model and (not LocalPlayer or model ~= LocalPlayer.Character) then
                local hum = model:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    local isPlayer = Players:GetPlayerFromCharacter(model) ~= nil
                    if isPlayer then
                        if not (Config.Combat.SilentAim.IgnoreTeammates and IsSilentAimFriendly(model, Players:GetPlayerFromCharacter(model))) then
                            isEntity = true
                        end
                    elseif Config.Combat.WallbangNPCs or Config.Combat.SilentAim.TargetNPCs then
                        if not IsSilentAimFriendly(model, nil) then
                            isEntity = true
                        end
                    end
                end
            end

            if isEntity then
                return hit, pos, norm, mat
            end

            table.insert(currentIgnore, hit)
        end

        return firstHit, firstPos, firstNorm, firstMat
    end

    local SilentAimOldIndex = nil
    local SilentAimHooked = false
    local NamecallOld = nil
    local NamecallHooked = false

    local function GetSilentAimRedirectedDirection(origin, originalDirection)
        if not Config.Combat.SilentAim.Enabled then return nil end
        local silentMethod = Config.Combat.SilentAim.Method or "Camera"
        if silentMethod ~= "Raycast" then return nil end
        if typeof(origin) ~= "Vector3" or typeof(originalDirection) ~= "Vector3" then return nil end

        local mag = originalDirection.Magnitude
        if mag <= 8 then return nil end

        local target = GetCachedSilentAimTarget()
        if not (target and target.Part and target.Part.Parent and target.Character and target.Character.Parent) then
            return nil
        end
        if Config.Combat.SilentAim.VisibilityCheck and not target.IsVisible and not Config.Combat.Wallbang then
            return nil
        end

        local toTarget = target.Position - origin
        if toTarget.Magnitude <= 0.001 then return nil end
        return toTarget.Unit * mag
    end

    local function InstallNamecallHook()
        if NamecallHooked then return true end
        if type(hookmetamethod) ~= "function" or type(checkcaller) ~= "function" then
            return false, "Executor lacks hookmetamethod/checkcaller"
        end

        local oldNamecall
        local ok, err = pcall(function()
            oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
                if self ~= Workspace or not ScriptRunning or (not Config.Combat.Wallbang and not Config.Combat.SilentAim.Enabled) then
                    return oldNamecall(self, ...)
                end

                local method = getnamecallmethod and getnamecallmethod() or ""
                if method ~= "Raycast" and method ~= "raycast"
                    and method ~= "FindPartOnRayWithIgnoreList" and method ~= "findPartOnRayWithIgnoreList"
                    and method ~= "FindPartOnRayWithWhitelist" and method ~= "findPartOnRayWithWhitelist"
                    and method ~= "FindPartOnRay" and method ~= "findPartOnRay"
                then
                    return oldNamecall(self, ...)
                end

                if checkcaller() then
                    return oldNamecall(self, ...)
                end

                if getcallingscript then
                    local s = getcallingscript()
                    if s and (s.Name:find("Camera") or s.Name == "Popper" or s.Name:find("Control")) then
                        if setnamecallmethod then setnamecallmethod(method) end
                        return oldNamecall(self, ...)
                    end
                end

                    if method == "Raycast" or method == "raycast" then
                        local origin, direction, raycastParams = ...
                        if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" then
                            local redirected = GetSilentAimRedirectedDirection(origin, direction)
                            local finalDirection = redirected or direction
                            if Config.Combat.Wallbang then
                                local result = performWallbangRaycast(origin, finalDirection, raycastParams, oldNamecall)
                                if result ~= nil then return result end
                            end
                            if redirected then
                                if setnamecallmethod then setnamecallmethod(method) end
                                return oldNamecall(self, origin, redirected, raycastParams)
                            end
                        end
                    elseif method == "FindPartOnRayWithIgnoreList" or method == "findPartOnRayWithIgnoreList" then
                        local ray, ignoreList, terrainCellsAreCubes, ignoreWater = ...
                        if typeof(ray) == "Ray" then
                            local redirected = GetSilentAimRedirectedDirection(ray.Origin, ray.Direction)
                            local finalRay = redirected and Ray.new(ray.Origin, redirected) or ray
                            if Config.Combat.Wallbang then
                                local part, pos, norm, mat = performWallbangFindPartOnRay(finalRay, ignoreList, terrainCellsAreCubes, ignoreWater, oldNamecall)
                                if part ~= nil then return part, pos, norm, mat end
                            end
                            if redirected then
                                if setnamecallmethod then setnamecallmethod(method) end
                                return oldNamecall(self, finalRay, ignoreList, terrainCellsAreCubes, ignoreWater)
                            end
                        end
                    elseif method == "FindPartOnRayWithWhitelist" or method == "findPartOnRayWithWhitelist" then
                        local ray, whitelist, ignoreWater = ...
                        if typeof(ray) == "Ray" then
                            local redirected = GetSilentAimRedirectedDirection(ray.Origin, ray.Direction)
                            if redirected then
                                if setnamecallmethod then setnamecallmethod(method) end
                                return oldNamecall(self, Ray.new(ray.Origin, redirected), whitelist, ignoreWater)
                            end
                        end
                    elseif method == "FindPartOnRay" or method == "findPartOnRay" then
                        local ray, ignoreDescendantsInstance, terrainCellsAreCubes, ignoreWater = ...
                        if typeof(ray) == "Ray" then
                            local redirected = GetSilentAimRedirectedDirection(ray.Origin, ray.Direction)
                            local finalRay = redirected and Ray.new(ray.Origin, redirected) or ray
                            if Config.Combat.Wallbang then
                                local ignoreList = ignoreDescendantsInstance and { ignoreDescendantsInstance } or {}
                                local part, pos, norm, mat = performWallbangFindPartOnRay(finalRay, ignoreList, terrainCellsAreCubes, ignoreWater, oldNamecall)
                                if part ~= nil then return part, pos, norm, mat end
                            end
                            if redirected then
                                if setnamecallmethod then setnamecallmethod(method) end
                                return oldNamecall(self, finalRay, ignoreDescendantsInstance, terrainCellsAreCubes, ignoreWater)
                            end
                        end
                    end

                if setnamecallmethod then setnamecallmethod(method) end
                return oldNamecall(self, ...)
            end)
        end)

        if not ok or type(oldNamecall) ~= "function" then
            return false, tostring(err or "hook installation failed")
        end

        NamecallOld = oldNamecall
        NamecallHooked = true
        return true
    end

    local function InstallSilentAimHook()
        InstallNamecallHook()
        if SilentAimHooked then return true end
        if not GetLocalMouse() then return false, "Local mouse unavailable" end
        if type(hookmetamethod) ~= "function" or type(checkcaller) ~= "function" then
            return false, "Executor lacks hookmetamethod/checkcaller"
        end

        local cachedMouse = GetLocalMouse()
        local oldIndex
        local ok, err = pcall(function()
            oldIndex = hookmetamethod(game, "__index", function(self, key)
                if (key ~= "ViewportPointToRay" and key ~= "ScreenPointToRay" and key ~= "Hit" and key ~= "Target" and key ~= "UnitRay")
                    or not ScriptRunning
                    or not Config.Combat.SilentAim.Enabled
                    or checkcaller()
                then
                    return oldIndex(self, key)
                end

                if cachedMouse and self == cachedMouse and (key == "Hit" or key == "Target" or key == "UnitRay") then
                    local target = GetCachedSilentAimTarget()
                    if target and target.Part and target.Part.Parent and target.Character and target.Character.Parent then
                        if not Config.Combat.SilentAim.VisibilityCheck or target.IsVisible or Config.Combat.Wallbang then
                            if key == "Hit" then
                                return CFrame.new(target.Position)
                            elseif key == "Target" then
                                return target.Part
                            elseif key == "UnitRay" then
                                local origin = (Camera and Camera.CFrame.Position) or Vector3.new()
                                local dir = target.Position - origin
                                if dir.Magnitude > 0.001 then
                                    return Ray.new(origin, dir.Unit)
                                end
                            end
                        end
                    end
                    return oldIndex(self, key)
                end

                local silentMethod = Config.Combat.SilentAim.Method or "Camera"

                -- Camera ray redirection
                if silentMethod == "Camera" and (key == "ViewportPointToRay" or key == "ScreenPointToRay") and self == Camera then
                    local original = oldIndex(self, key)
                        if type(original) ~= "function" then return original end

                        local wrapper = SilentAimCameraWrappers[key]
                        if not wrapper then
                            wrapper = function(cam, x, y, ...)
                                if not ScriptRunning or not Config.Combat.SilentAim.Enabled then
                                    return original(cam, x, y, ...)
                                end

                                local currentMethod = Config.Combat.SilentAim.Method or "Camera"
                                if currentMethod ~= "Camera" then
                                    return original(cam, x, y, ...)
                                end

                                if getcallingscript then
                                    local s = getcallingscript()
                                    if s and (s.Name:find("Camera") or s.Name == "Popper" or s.Name:find("Control")) then
                                        return original(cam, x, y, ...)
                                    end
                                end

                                local target = GetCachedSilentAimTarget()
                                if target and target.Part and target.Part.Parent and target.Character and target.Character.Parent then
                                    if not Config.Combat.SilentAim.VisibilityCheck or target.IsVisible or Config.Combat.Wallbang then
                                        local origin = cam.CFrame.Position
                                        local direction = target.Position - origin
                                        if direction.Magnitude > 0.001 then
                                            return Ray.new(origin, direction.Unit)
                                        end
                                    end
                                end

                                return original(cam, x, y, ...)
                            end
                            SilentAimCameraWrappers[key] = wrapper
                        end
                        return wrapper
                end

                return oldIndex(self, key)
            end)
        end)

        if not ok or type(oldIndex) ~= "function" then
            return false, tostring(err or "hook installation failed")
        end

        SilentAimOldIndex = oldIndex
        SilentAimHooked = true
        return true
    end

    local function UninstallSilentAimHook()
        table.clear(SilentAimCameraWrappers)
        table.clear(SilentAimWorkspaceWrappers)
    end

    -- Wallbang Hook (shares unified __namecall hook with Silent Aim)
    local function InstallWallbangHook()
        InstallSilentAimHook()
        return InstallNamecallHook()
    end

    local function UninstallWallbangHook()
        table.clear(SilentAimWorkspaceWrappers)
    end

    -- The hook is installed on demand by the Silent Aim toggle.

    -- =========================================================================
    -- 5. COMBAT: FOV CIRCLE
    -- =========================================================================
    local FOVCircle = CreateDrawing("Circle", {
        Thickness = 0.5, NumSides = 64,
        Radius = Config.Combat.FOV, Filled = false,
        Color = Config.Combat.FOVColor, Visible = false
    })

    local AimlockFOVCircle = CreateDrawing("Circle", {
        Thickness = 0.5, NumSides = 64,
        Radius = Config.Combat.Aimlock.FOV, Filled = false,
        Color = Config.Combat.Aimlock.FOVColor, Visible = false
    })

    local FOVVisibleText = CreateDrawing("Text", {
        Size = 13, Center = true, Outline = true,
        Color = Color3.fromRGB(0, 255, 0), Visible = false, Font = 2,
        ZIndex = 12,
    })

    local AimlockFOVVisibleText = CreateDrawing("Text", {
        Size = 13, Center = true, Outline = true,
        Color = Color3.fromRGB(0, 255, 0), Visible = false, Font = 2,
        ZIndex = 12,
    })

    local SilentAimTracer = CreateDrawing("Line", {
        Thickness = 0.7, Color = Config.Combat.SilentAim.TracerColor or Color3.fromRGB(0, 255, 0), Visible = false, ZIndex = 15
    })

    local AimlockTracer = CreateDrawing("Line", {
        Thickness = 0.7, Color = Color3.fromRGB(0, 255, 0), Visible = false, ZIndex = 15
    })



    -- =========================================================================
    -- GUN MODS: CHAMS, BULLET TRACERS & RAPID FIRE
    -- =========================================================================
    -- =========================================================================
    -- 6. GUN MODS: CHAMS, BULLET TRACERS & RAPID FIRE (MAX 15%)
    -- =========================================================================
    local GunHighlight = nil

    local function UpdateGunChams()
        if not Config.GunMods.GunChams then
            if GunHighlight then pcall(function() GunHighlight:Destroy() end); GunHighlight = nil end
            return
        end

        local char = LocalPlayer and LocalPlayer.Character
        local tool = char and char:FindFirstChildOfClass("Tool")
        local vmTool = nil

        if Camera then
            for _, c in ipairs(Camera:GetChildren()) do
                if c:IsA("Model") and (c.Name:lower():find("gun") or c.Name:lower():find("weapon") or c.Name:lower():find("view") or c:FindFirstChildOfClass("Tool")) then
                    vmTool = c; break
                end
            end
        end

        local target = tool or vmTool
        if target then
            if not GunHighlight or GunHighlight.Adornee ~= target then
                if GunHighlight then pcall(function() GunHighlight:Destroy() end) end
                local hl = Instance.new("Highlight")
                hl.Name = "Storm_GunChams"
                hl.FillColor = Config.GunMods.GunChamsColor
                hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                hl.FillTransparency = Config.GunMods.GunChamsTransparency
                hl.OutlineTransparency = 0
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                hl.Adornee = target
                hl.Parent = (Library and Library.ScreenGui) or getSafeUIParent()
                GunHighlight = hl
            else
                GunHighlight.FillColor = Config.GunMods.GunChamsColor
                GunHighlight.FillTransparency = Config.GunMods.GunChamsTransparency
                GunHighlight.Enabled = true
            end
        else
            if GunHighlight then pcall(function() GunHighlight:Destroy() end); GunHighlight = nil end
        end
    end

    local WeaponNameKeywords = {
        "gun", "rifle", "pistol", "smg", "shotgun", "sniper", "carbine", "revolver",
        "firearm", "weapon", "ak47", "ak-47", "ak74", "ak-74", "m4", "mp5", "uzi",
        "awp", "dmr", "lmg", "scar", "famas", "aug", "p90", "mp7", "m249", "rpg",
        "glock", "deagle", "vector", "galil", "g36", "tar-21",
    }

    local function IsWeaponTool(tool)
        if not tool or not tool:IsA("Tool") then return false end

        local lowerName = tool.Name:lower()
        for _, keyword in ipairs(WeaponNameKeywords) do
            if lowerName:find(keyword, 1, true) then return true end
        end

        for _, partName in ipairs({"Muzzle", "Barrel", "FirePoint", "Nozzle", "GunBarrel"}) do
            if tool:FindFirstChild(partName, true) then return true end
        end

        for _, attributeName in ipairs({"Damage", "FireRate", "RPM", "Ammo", "ClipSize", "Spread"}) do
            if tool:GetAttribute(attributeName) ~= nil then return true end
        end

        return false
    end

    local function GetMuzzlePart(tool)
        if not tool then return nil end

        for _, partName in ipairs({"Muzzle", "FirePoint", "Barrel", "Nozzle", "Tip", "GunBarrel", "Handle"}) do
            local part = tool:FindFirstChild(partName, true)
            if part and part:IsA("BasePart") then return part end
        end

        for _, descendant in ipairs(tool:GetDescendants()) do
            if descendant:IsA("BasePart") then return descendant end
        end

        return nil
    end

    local function UpdateSilentAimTracer(origin)
        if not SilentAimTracer then return end
        if not Config.Combat.ShowFOV then
            SilentAimTracer.Visible = false
            return
        end

        local target = GetCachedSilentAimTarget()
        local isVisible = nil

        if target and target.Part and target.Part.Parent and target.Character then
            isVisible = target.IsVisible
        else
            local fovTarget, fovVis = GetCachedFOVTarget()
            if fovTarget and fovTarget.Part and fovTarget.Part.Parent and fovTarget.Character then
                target = fovTarget
                isVisible = fovVis
            end
        end

        if not target or not target.Part or not target.Part.Parent or not target.Character then
            SilentAimTracer.Visible = false
            return
        end

        local partPos = target.Position or target.Part.Position
        local screenPos, onScreen = WorldToScreen(partPos)
        if not onScreen then
            SilentAimTracer.Visible = false
            return
        end

        if isVisible == nil then
            isVisible = IsSilentAimVisible(target.Part, target.Character, true)
        end

        SilentAimTracer.Thickness = 0.7
        SilentAimTracer.ZIndex = 15
        SilentAimTracer.Color = isVisible and Color3.fromRGB(0, 255, 0) or Color3.fromRGB(255, 0, 0)
        SilentAimTracer.From = origin
        SilentAimTracer.To = screenPos
        SilentAimTracer.Visible = true
    end

    local function GetTracerEndPosition()
        local silentTarget = GetCachedSilentAimTarget()
        if silentTarget then return silentTarget.Position end

        local mousePos = UserInputService:GetMouseLocation()
        local unitRay = Camera:ViewportPointToRay(mousePos.X, mousePos.Y)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        local filter = { Camera }
        if LocalPlayer.Character then table.insert(filter, LocalPlayer.Character) end
        params.FilterDescendantsInstances = filter

        local result = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 2000, params)
        return result and result.Position or (unitRay.Origin + unitRay.Direction * 1000)
    end

    local function CreateTracerPart(fromPos, toPos, color, thickness, transparency)
        local distance = (toPos - fromPos).Magnitude
        if distance <= 1 then return nil end

        local part = Instance.new("Part")
        part.Name = "Storm_Tracer"
        part.Anchored = true
        part.CanCollide = false
        part.CastShadow = false
        part.Material = Enum.Material.Neon
        part.Color = color
        part.Size = Vector3.new(thickness, thickness, distance)
        part.CFrame = CFrame.new(fromPos, toPos) * CFrame.new(0, 0, -distance / 2)
        part.Transparency = transparency
        part.Parent = Workspace
        TrackInstance(part)
        return part
    end

    local function FadeTracerPart(part, duration)
        if not part then return end

        local fadeTween = TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Transparency = 1,
            Size = Vector3.new(0.01, 0.01, part.Size.Z),
        })
        fadeTween:Play()
        fadeTween.Completed:Connect(function() pcall(function() part:Destroy() end) end)
    end

    local function SpawnClassicTracer(fromPos, toPos, color)
        FadeTracerPart(CreateTracerPart(fromPos, toPos, color, 0.08, 0.1), Config.GunMods.TracerDuration)
    end

    local function SpawnLaserTracer(fromPos, toPos, color)
        local part = CreateTracerPart(fromPos, toPos, color, 0.2, 0)
        if not part then return end

        local light = Instance.new("PointLight")
        light.Color = color
        light.Range = 16
        light.Brightness = 2
        light.Shadows = false
        light.Parent = part

        FadeTracerPart(part, Config.GunMods.TracerDuration)
    end

    local function SpawnBeamTracer(fromPos, toPos, color)
        local distance = (toPos - fromPos).Magnitude
        if distance <= 1 then return end

        local startPart = Instance.new("Part")
        startPart.Name = "Storm_TracerBeamStart"
        startPart.Anchored = true
        startPart.CanCollide = false
        startPart.CastShadow = false
        startPart.Transparency = 1
        startPart.Size = Vector3.new(0.1, 0.1, 0.1)
        startPart.CFrame = CFrame.new(fromPos)
        startPart.Parent = Workspace
        TrackInstance(startPart)

        local endPart = Instance.new("Part")
        endPart.Name = "Storm_TracerBeamEnd"
        endPart.Anchored = true
        endPart.CanCollide = false
        endPart.CastShadow = false
        endPart.Transparency = 1
        endPart.Size = Vector3.new(0.1, 0.1, 0.1)
        endPart.CFrame = CFrame.new(toPos)
        endPart.Parent = Workspace
        TrackInstance(endPart)

        local attachment0 = Instance.new("Attachment")
        attachment0.Parent = startPart
        local attachment1 = Instance.new("Attachment")
        attachment1.Parent = endPart

        local beam = Instance.new("Beam")
        beam.Attachment0 = attachment0
        beam.Attachment1 = attachment1
        beam.Color = ColorSequence.new(color)
        beam.Width0 = 0.35
        beam.Width1 = 0.08
        beam.FaceCamera = true
        beam.LightEmission = 1
        beam.TextureMode = Enum.TextureMode.Stretch
        beam.Segments = 1
        beam.Transparency = NumberSequence.new(0)
        beam.Parent = startPart

        local duration = Config.GunMods.TracerDuration
        pcall(function()
            local fadeTween = TweenService:Create(beam, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                Transparency = NumberSequence.new(1),
            })
            fadeTween:Play()
        end)

        task.delay(duration + 0.1, function()
            pcall(function() startPart:Destroy() end)
            pcall(function() endPart:Destroy() end)
        end)
    end

    local function SpawnLightningTracer(fromPos, toPos, color)
        local distance = (toPos - fromPos).Magnitude
        if distance <= 1 then return end

        local direction = (toPos - fromPos).Unit
        local up = math.abs(direction.Y) > 0.95 and Vector3.new(1, 0, 0) or Vector3.new(0, 1, 0)
        local right = direction:Cross(up).Unit
        local up2 = right:Cross(direction).Unit
        local spread = math.clamp(distance * 0.02, 0.2, 1.5)

        local folder = Instance.new("Folder")
        folder.Name = "Storm_LightningTracer"
        folder.Parent = Workspace
        TrackInstance(folder)

        local segments = 7
        local previous = fromPos
        local parts = {}

        for i = 1, segments do
            local alpha = i / segments
            local point = fromPos:Lerp(toPos, alpha)
            if i < segments then
                point = point
                    + right * (math.random() * spread * 2 - spread)
                    + up2 * (math.random() * spread * 2 - spread)
            end

            local segmentDistance = (point - previous).Magnitude
            if segmentDistance > 0.05 then
                local part = Instance.new("Part")
                part.Name = "Storm_LightningSegment"
                part.Anchored = true
                part.CanCollide = false
                part.CastShadow = false
                part.Material = Enum.Material.Neon
                part.Color = color
                part.Size = Vector3.new(0.08, 0.08, segmentDistance)
                part.CFrame = CFrame.new(previous, point) * CFrame.new(0, 0, -segmentDistance / 2)
                part.Transparency = 0
                part.Parent = folder
                table.insert(parts, part)
            end

            previous = point
        end

        local duration = Config.GunMods.TracerDuration
        local tweenInfo = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        for _, part in ipairs(parts) do
            TweenService:Create(part, tweenInfo, { Transparency = 1 }):Play()
        end

        task.delay(duration + 0.1, function()
            pcall(function() folder:Destroy() end)
        end)
    end

    local function SpawnTracer(fromPos, toPos, color)
        local style = Config.GunMods.TracerStyle
        if style == "Laser" then
            SpawnLaserTracer(fromPos, toPos, color)
        elseif style == "Beam" then
            SpawnBeamTracer(fromPos, toPos, color)
        elseif style == "Lightning" then
            SpawnLightningTracer(fromPos, toPos, color)
        else
            SpawnClassicTracer(fromPos, toPos, color)
        end
    end

    local TracerToolConnection = nil
    local TracerBoundTool = nil
    local LastTracerFireTime = 0

    local function FireBulletTracerFromOrigin()
        if not ScriptRunning or not Config.GunMods.BulletTracers or not Camera then return end
        local now = os.clock()
        if (now - LastTracerFireTime) < 0.05 then return end
        LastTracerFireTime = now

        local char = LocalPlayer and LocalPlayer.Character
        local tool = char and char:FindFirstChildOfClass("Tool")
        local muzzle = tool and GetMuzzlePart(tool)
        if not muzzle and Camera then
            for _, c in ipairs(Camera:GetChildren()) do
                if c:IsA("Model") then
                    muzzle = GetMuzzlePart(c)
                    if muzzle then break end
                end
            end
        end
        local fromPos = muzzle and muzzle.Position or (Camera.CFrame.Position + Camera.CFrame.LookVector * 1.5)
        local toPos = GetTracerEndPosition()
        SpawnTracer(fromPos, toPos, Config.GunMods.BulletTracerColor)
    end

    local function UpdateTracerToolBinding()
        local character = LocalPlayer and LocalPlayer.Character
        local tool = character and character:FindFirstChildOfClass("Tool")
        if tool == TracerBoundTool then return end

        if TracerToolConnection then
            TracerToolConnection:Disconnect()
            TracerToolConnection = nil
        end

        TracerBoundTool = tool
        if not tool then return end

        TracerToolConnection = tool.Activated:Connect(function()
            if not ScriptRunning or not Config.GunMods.BulletTracers or not Camera then return end
            if tool.Parent ~= LocalPlayer.Character then return end
            FireBulletTracerFromOrigin()
        end)
    end

    RegisterConnection(UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed or not ScriptRunning or not Config.GunMods.BulletTracers then return end
        if Library and Library.MainOuter and Library.MainOuter.Visible then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            FireBulletTracerFromOrigin()
        end
    end))

    RegisterConnection(RunService.Heartbeat:Connect(UpdateTracerToolBinding))

    -- Rapid Fire Engine (Reduces delay by capped 15% and boosts tool activation)
    local LastShotTime = 0
    local function ApplyRapidFire(tool)
        if not Config.GunMods.RapidFire or not tool then return end
        local boostPercent = math.clamp(Config.GunMods.RapidFireBoost, 1, 15)
        local multiplier = 1 - (boostPercent / 100)

        pcall(function()
            for _, attr in ipairs({"Cooldown", "FireRate", "ShootDelay", "Delay", "RPM"}) do
                local val = tool:GetAttribute(attr)
                if val and type(val) == "number" and val > 0 then
                    tool:SetAttribute(attr, val * multiplier)
                end
            end

            for _, child in ipairs(tool:GetDescendants()) do
                if child:IsA("NumberValue") and (child.Name:find("Delay") or child.Name:find("Cooldown") or child.Name:find("Rate")) then
                    if not child:GetAttribute("OriginalVal") then
                        child:SetAttribute("OriginalVal", child.Value)
                    end
                    child.Value = child:GetAttribute("OriginalVal") * multiplier
                end
            end
        end)
    end

    -- Rapid Fire Auto-Cycle when holding Left Click
    RegisterConnection(RunService.Heartbeat:Connect(function()
        if not ScriptRunning or not Config.GunMods.RapidFire then return end
        if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
            local char = LocalPlayer.Character
            local tool = char and char:FindFirstChildOfClass("Tool")
            if tool then
                ApplyRapidFire(tool)
                local boostPercent = math.clamp(Config.GunMods.RapidFireBoost, 1, 15)
                local interval = 0.12 * (1 - (boostPercent / 100))
                if (tick() - LastShotTime) >= interval then
                    LastShotTime = tick()
                    pcall(function() tool:Activate() end)
                end
            end
        end
    end))

    -- =========================================================================
    -- 7. PLAYER: FOV CHANGER & ARM CHAMS

    -- =========================================================================
    -- PLAYER: FOV CHANGER & ARM CHAMS
    -- =========================================================================
    -- =========================================================================
    local ArmHighlight = nil

    local function UpdateArmChams()
        if not Config.PlayerMods.ArmChams then
            if ArmHighlight then pcall(function() ArmHighlight:Destroy() end); ArmHighlight = nil end
            return
        end

        local char = LocalPlayer and LocalPlayer.Character
        local vm = nil
        if Camera then
            for _, c in ipairs(Camera:GetChildren()) do
                if c:IsA("Model") and (c.Name:lower():find("arm") or c.Name:lower():find("view") or c.Name:lower():find("hand")) then
                    vm = c; break
                end
            end
        end

        local target = vm or char
        if target then
            if not ArmHighlight or ArmHighlight.Adornee ~= target then
                if ArmHighlight then pcall(function() ArmHighlight:Destroy() end) end
                local hl = Instance.new("Highlight")
                hl.Name = "Storm_ArmChams"
                hl.FillColor = Config.PlayerMods.ArmChamsColor
                hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                hl.FillTransparency = Config.PlayerMods.ArmChamsTransparency
                hl.OutlineTransparency = 0
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                hl.Adornee = target
                hl.Parent = (Library and Library.ScreenGui) or getSafeUIParent()
                ArmHighlight = hl
            else
                ArmHighlight.FillColor = Config.PlayerMods.ArmChamsColor
                ArmHighlight.FillTransparency = Config.PlayerMods.ArmChamsTransparency
                ArmHighlight.Enabled = true
            end
        else
            if ArmHighlight then pcall(function() ArmHighlight:Destroy() end); ArmHighlight = nil end
        end
    end




    -- =========================================================================
    -- ESP: 2D BOX, CORNER BOX, PLAYER/RESOURCE/CRATE ESP & SCANNERS
    -- =========================================================================
    -- =========================================================================
    -- 9. ESP: 2D BOX, CORNER BOX & FUST RESOURCES / CRATES
    -- =========================================================================
    local function RemoveESP(instance)
        if not ESPObjects[instance] then return end
        pcall(function()
            for _, d in pairs(ESPObjects[instance].Drawings) do
                if type(d) == "table" and d.Remove then
                    d:Remove()
                elseif type(d) == "table" then
                    -- nested table (e.g. SkeletonLines array)
                    for _, sub in pairs(d) do
                        if sub and sub.Remove then sub:Remove() end
                    end
                end
            end
            if ESPObjects[instance].Highlight then ESPObjects[instance].Highlight:Destroy() end
        end)
        ESPObjects[instance] = nil
        if VisiblePartCache then VisiblePartCache[instance] = nil end
    end

    local function CleanupESP()
        for _, esp in pairs(ESPObjects) do
            pcall(function()
                for _, d in pairs(esp.Drawings) do
                    if type(d) == "table" and d.Remove then
                        d:Remove()
                    elseif type(d) == "table" then
                        for _, sub in pairs(d) do
                            if sub and sub.Remove then sub:Remove() end
                        end
                    end
                end
                if esp.Highlight then esp.Highlight:Destroy() end
            end)
        end
        ESPObjects = {}
        if VisiblePartCache then table.clear(VisiblePartCache) end
    end

    -- Inventory Viewer: on-demand, client-visible inventory summaries. The cache
    -- prevents a full descendant scan for every player on every render frame.
    local InventoryViewer = {
        Cache = {},
        Lifetime = 1.0,
    }

    local ItemIconCache = {}
    local ItemIconCacheBuilt = false
    local function ResolveItemIconByName(itemName, instance)
        if instance then
            if instance:IsA("Tool") and type(instance.TextureId) == "string" and instance.TextureId ~= "" then
                return instance.TextureId
            end
            for _, attrName in ipairs({ "Icon", "Image", "Texture", "Thumbnail", "ImageId", "AssetId" }) do
                local ok, val = pcall(function() return instance:GetAttribute(attrName) end)
                if ok and val and tostring(val) ~= "" then
                    local s = tostring(val)
                    return tonumber(s) and ("rbxassetid://" .. s) or s
                end
            end
            local okDesc, descList = pcall(function() return instance:GetDescendants() end)
            if okDesc and descList then
                for _, d in ipairs(descList) do
                    if (d:IsA("ImageLabel") or d:IsA("ImageButton")) and type(d.Image) == "string" and d.Image ~= "" then
                        return d.Image
                    elseif (d:IsA("Decal") or d:IsA("Texture")) and type(d.Texture) == "string" and d.Texture ~= "" then
                        return d.Texture
                    elseif d:IsA("StringValue") and type(d.Value) == "string" and d.Value ~= "" then
                        local nl = string.lower(d.Name)
                        if nl:find("icon") or nl:find("image") or nl:find("texture") then
                            return tonumber(d.Value) and ("rbxassetid://" .. d.Value) or d.Value
                        end
                    end
                end
            end
        end

        if not ItemIconCacheBuilt then
            ItemIconCacheBuilt = true
            pcall(function()
                local rs = game:GetService("ReplicatedStorage")
                for _, d in ipairs(rs:GetDescendants()) do
                    if d:IsA("Tool") and type(d.TextureId) == "string" and d.TextureId ~= "" then
                        ItemIconCache[string.lower(d.Name)] = d.TextureId
                    elseif (d:IsA("ImageLabel") or d:IsA("ImageButton")) and type(d.Image) == "string" and d.Image ~= "" and d.Parent then
                        local pName = string.lower(d.Parent.Name)
                        if not ItemIconCache[pName] then
                            ItemIconCache[pName] = d.Image
                        end
                    end
                end
            end)
        end

        if type(itemName) == "string" and itemName ~= "" then
            local found = ItemIconCache[string.lower(itemName)]
            if found then return found end
        end
        return "rbxasset://textures/ui/InspectMenu/ico_item.png"
    end

    local function GetInventoryTools(targetPlayer, character)
        local tools, seen = {}, {}

        local function collect(container, recursive)
            if not container then return end
            local ok, list = pcall(function()
                return recursive and container:GetDescendants() or container:GetChildren()
            end)
            if not ok or not list then return end
            for _, descendant in ipairs(list) do
                if descendant:IsA("Tool") and descendant.Name ~= "" and not seen[descendant.Name] then
                    seen[descendant.Name] = true
                    table.insert(tools, { Name = descendant.Name, Icon = ResolveItemIconByName(descendant.Name, descendant) })
                elseif descendant:IsA("StringValue") and descendant.Value ~= "" and not seen[descendant.Value] then
                    seen[descendant.Value] = true
                    table.insert(tools, { Name = descendant.Value, Icon = ResolveItemIconByName(descendant.Value, descendant) })
                elseif descendant:IsA("ObjectValue") and descendant.Value and descendant.Value.Name ~= "" and not seen[descendant.Value.Name] then
                    seen[descendant.Value.Name] = true
                    table.insert(tools, { Name = descendant.Value.Name, Icon = ResolveItemIconByName(descendant.Value.Name, descendant.Value) })
                end
            end
        end

        -- Direct tools under Player, plus Backpack, StarterGear, and Character containers.
        collect(targetPlayer, false)
        collect(targetPlayer:FindFirstChildOfClass("Backpack"), true)
        collect(targetPlayer:FindFirstChild("StarterGear"), true)
        collect(character, true)

        -- Also check non-accessory weapon/item Models attached to the character.
        if character then
            for _, child in ipairs(character:GetChildren()) do
                if child:IsA("Model") and not seen[child.Name] then
                    if child:FindFirstChild("Handle") or child:FindFirstChild("Muzzle") or child:FindFirstChild("Barrel") or child:FindFirstChild("FirePoint") then
                        seen[child.Name] = true
                        table.insert(tools, { Name = child.Name, Icon = ResolveItemIconByName(child.Name, child) })
                    end
                end
            end
        end

        -- Some games place inventory items inside a custom folder under the Player.
        for _, child in ipairs(targetPlayer:GetChildren()) do
            if child:IsA("Folder") then
                local lowerName = child.Name:lower()
                if lowerName:find("inventory") or lowerName:find("item")
                    or lowerName:find("tool") or lowerName:find("weapon")
                    or lowerName:find("hotbar") or lowerName:find("loadout")
                    or lowerName:find("gear") then
                    collect(child, true)
                end
            end
        end

        table.sort(tools, function(a, b) return a.Name < b.Name end)
        return tools
    end

    local function GetInventoryStats(targetPlayer)
        local stats = {}
        local leaderstats = targetPlayer:FindFirstChild("leaderstats")
        if leaderstats then
            for _, stat in ipairs(leaderstats:GetChildren()) do
                if stat:IsA("ValueBase") then
                    local ok, value = pcall(function() return stat.Value end)
                    if ok then
                        table.insert(stats, { Name = stat.Name, Value = tostring(value) })
                    end
                end
            end
        end
        table.sort(stats, function(a, b) return a.Name < b.Name end)
        return stats
    end

    local function CollectInventoryAttributes(source, attributes, seen)
        if not source then return end

        local ok, values = pcall(function() return source:GetAttributes() end)
        if not ok or not values then return end

        local names = {}
        for name in pairs(values) do table.insert(names, name) end
        table.sort(names)

        for _, name in ipairs(names) do
            local value = values[name]
            local valueType = type(value)
            if not seen[name] and (valueType == "string" or valueType == "number" or valueType == "boolean") then
                seen[name] = true
                local text = tostring(value)
                if #text > 36 then text = text:sub(1, 33) .. "..." end
                table.insert(attributes, { Name = name, Value = text })
            end
        end
    end

    local function BuildInventoryView(targetPlayer)
        if not targetPlayer then return nil end

        local now = os.clock()
        local cached = InventoryViewer.Cache[targetPlayer]
        if cached and now < cached.Expires then return cached end

        local character = targetPlayer.Character
        local equipped = character and character:FindFirstChildOfClass("Tool")
        local equippedIcon = nil
        if equipped then
            equippedIcon = (type(equipped.TextureId) == "string" and equipped.TextureId ~= "")
                and equipped.TextureId
                or "rbxasset://textures/ui/InspectMenu/ico_item.png"
        end
        local attributes, seenAttributes = {}, {}
        CollectInventoryAttributes(targetPlayer, attributes, seenAttributes)
        CollectInventoryAttributes(character, attributes, seenAttributes)

        local view = {
            Tools = GetInventoryTools(targetPlayer, character),
            Equipped = equipped and equipped.Name or nil,
            EquippedIcon = equippedIcon,
            Stats = GetInventoryStats(targetPlayer),
            Attributes = attributes,
            Expires = now + InventoryViewer.Lifetime,
        }

        InventoryViewer.Cache[targetPlayer] = view
        return view
    end

    local function TrimInventoryLine(text, maxLength)
        text = tostring(text or "")
        if #text > maxLength then
            return text:sub(1, maxLength - 3) .. "..."
        end
        return text
    end

    local function FormatInventoryView(view)
        if not view then return nil end

        local lines = { "[ Inventory ]" }
        if view.Equipped and view.Equipped ~= "None" and view.Equipped ~= "" then
            table.insert(lines, "Held: " .. view.Equipped)
        end

        if #view.Tools == 0 then
            if not view.Equipped or view.Equipped == "None" or view.Equipped == "" then
                table.insert(lines, "Empty")
            end
        else
            local maxItems = 3
            for i = 1, math.min(#view.Tools, maxItems) do
                table.insert(lines, "• " .. view.Tools[i].Name)
            end
            if #view.Tools > maxItems then
                table.insert(lines, string.format("+%d more", #view.Tools - maxItems))
            end
        end

        for i, line in ipairs(lines) do
            lines[i] = TrimInventoryLine(line, 24)
        end

        return lines
    end

    local function GetInventoryViewerLines(targetPlayer)
        local ok, lines = pcall(function()
            return FormatInventoryView(BuildInventoryView(targetPlayer))
        end)
        return ok and lines or nil
    end

    RegisterConnection(Players.PlayerRemoving:Connect(function(player)
        -- Clean up ESP drawings for the leaving player's character immediately
        if player.Character then
            pcall(function() RemoveESP(player.Character) end)
        end
        InventoryViewer.Cache[player] = nil
    end))

    local function CreateESP(instance, espType, color, displayName, subType)
        if ESPObjects[instance] then return end
        local esp = {
            Instance    = instance,
            Type        = espType,
            SubType     = subType,
            Color       = color,
            DisplayName = displayName or instance.Name,
            Player      = espType == "Player" and Players:GetPlayerFromCharacter(instance) or nil,
            Drawings    = {},
            Highlight   = nil,
        }

        -- High-clarity 2D box outline
        esp.Drawings.Box = CreateDrawing("Square", {
            Thickness = 0.7, Filled = false,
            Color = Color3.fromRGB(255, 255, 255), Visible = false, ZIndex = 6
        })

        -- Corner Box Lines (8 lines)
        esp.Drawings.CornerLines = {}
        for i = 1, 8 do
            esp.Drawings.CornerLines[i] = CreateDrawing("Line", {
                Thickness = 0.7, Color = Color3.fromRGB(255, 255, 255), Visible = false, ZIndex = 6
            })
        end

        esp.Drawings.Name = CreateDrawing("Text", { Size = 13, Center = true, Outline = true, Color = Color3.fromRGB(255,255,255), Visible = false, Font = 2, ZIndex = 10 })
        esp.Drawings.Distance = CreateDrawing("Text", { Size = 12, Center = true, Outline = true, Color = Color3.fromRGB(225,225,225), Visible = false, Font = 2, ZIndex = 10 })
        esp.Drawings.Tracer = CreateDrawing("Line", { Thickness = 0.7, Color = Config.ESP.Colors.PlayerTracer or Color3.fromRGB(255,255,255), Visible = false, ZIndex = 5 })

        if espType == "Player" or espType == "Scav" then
            esp.Drawings.HealthBarBG = CreateDrawing("Square", { Thickness = 1, Filled = true, Color = Color3.fromRGB(15,15,15), Visible = false, ZIndex = 6 })
            esp.Drawings.HealthBar = CreateDrawing("Square", { Thickness = 1, Filled = true, Color = Color3.fromRGB(0,255,0), Visible = false, ZIndex = 7 })
            esp.Drawings.HealthText = CreateDrawing("Text", { Size = 11, Center = true, Outline = true, Color = Color3.fromRGB(255,255,255), Visible = false, Font = 2, ZIndex = 11 })
        end

        if espType == "Player" then
            esp.Drawings.InventoryBG = CreateDrawing("Square", { Filled = true, Transparency = 0.85, Color = (Library and Library.BackgroundColor) or Color3.fromRGB(20, 20, 20), Visible = false, ZIndex = 10 })
            esp.Drawings.InventoryBorder = CreateDrawing("Square", { Thickness = 1, Filled = false, Color = (Library and Library.AccentColor) or Color3.fromRGB(168, 85, 247), Visible = false, ZIndex = 11 })
            esp.Drawings.Inventory = CreateDrawing("Text", { Size = 11, Center = true, Outline = true, Color = (Library and Library.FontColor) or Color3.fromRGB(245,245,245), Visible = false, Font = 2, ZIndex = 12 })
            esp.Drawings.InventoryIcons = {}
            for i = 1, 6 do
                esp.Drawings.InventoryIcons[i] = CreateDrawing("Image", {
                    Size = Vector2.new(20, 20), Visible = false, ZIndex = 12, Outline = true
                })
            end

            -- Skeleton lines (11 bone connections for stickman skeleton)
            esp.Drawings.SkeletonLines = {}
            for i = 1, 16 do
                esp.Drawings.SkeletonLines[i] = CreateDrawing("Line", {
                    Thickness = 0.8, Color = Color3.fromRGB(255,255,255), Visible = false, ZIndex = 8
                })
            end

            -- Head circle outline (sized dynamically to head)
            esp.Drawings.HeadDot = CreateDrawing("Circle", {
                Thickness = 1, Radius = 10, Filled = false,
                Color = Color3.fromRGB(255,255,255), Visible = false, ZIndex = 9
            })

            -- Look Position short arrow (shaft + 2 barb lines)
            esp.Drawings.LookArrowShaft = CreateDrawing("Line", {
                Thickness = 1, Color = Config.ESP.Colors.LookPosition or Color3.fromRGB(255, 65, 90), Visible = false, ZIndex = 8
            })
            esp.Drawings.LookArrowBarbL = CreateDrawing("Line", {
                Thickness = 1, Color = Config.ESP.Colors.LookPosition or Color3.fromRGB(255, 65, 90), Visible = false, ZIndex = 8
            })
            esp.Drawings.LookArrowBarbR = CreateDrawing("Line", {
                Thickness = 1, Color = Config.ESP.Colors.LookPosition or Color3.fromRGB(255, 65, 90), Visible = false, ZIndex = 8
            })
            esp.Drawings.LookRay = esp.Drawings.LookArrowShaft

            -- Avatar ESP (shows player headshot thumbnail above name)
            esp.Drawings.Avatar = CreateDrawing("Image", {
                Size = Vector2.new(24, 24), Visible = false, ZIndex = 11, Outline = true
            })
        end

        if espType == "Player" or espType == "Crate" or espType == "Scav" then
            pcall(function()
                if instance and instance:IsDescendantOf(game) then
                    local hl = Instance.new("Highlight")
                    hl.Name = "HL_" .. tostring(math.random(100000, 999999))
                    hl.Adornee = instance
                    hl.FillColor = color
                    hl.OutlineColor = color
                    hl.FillTransparency = Config.ESP.ChamsTransparency
                    hl.OutlineTransparency = Config.ESP.OutlineTransparency
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.Enabled = false
                    hl.Parent = (Library and Library.ScreenGui) or getSafeUIParent()
                    esp.Highlight = hl
                end
            end)
        end

        ESPObjects[instance] = esp
    end

    local function hideESP(esp)
        for _, d in pairs(esp.Drawings) do
            if type(d) == "table" and d._props ~= nil then
                d.Visible = false
            elseif type(d) == "table" then
                -- nested array (SkeletonLines, CornerLines)
                for _, sub in pairs(d) do if sub and sub.Visible ~= nil then sub.Visible = false end end
            elseif d and d.Visible ~= nil then
                d.Visible = false
            end
        end
        if esp.Highlight then esp.Highlight.Enabled = false end
    end

    -- Render Corner Box lines
    local function RenderCornerBox(esp, bx, by, w, h, color)
        local cornerSize = math.clamp(w / 4, 3, 14)
        local lines = esp.Drawings.CornerLines
        if not lines or #lines < 8 then return end

        -- Top-Left
        lines[1].From = Vector2.new(bx, by); lines[1].To = Vector2.new(bx + cornerSize, by)
        lines[2].From = Vector2.new(bx, by); lines[2].To = Vector2.new(bx, by + cornerSize)

        -- Top-Right
        lines[3].From = Vector2.new(bx + w, by); lines[3].To = Vector2.new(bx + w - cornerSize, by)
        lines[4].From = Vector2.new(bx + w, by); lines[4].To = Vector2.new(bx + w, by + cornerSize)

        -- Bottom-Left
        lines[5].From = Vector2.new(bx, by + h); lines[5].To = Vector2.new(bx + cornerSize, by + h)
        lines[6].From = Vector2.new(bx, by + h); lines[6].To = Vector2.new(bx, by + h - cornerSize)

        -- Bottom-Right
        lines[7].From = Vector2.new(bx + w, by + h); lines[7].To = Vector2.new(bx + w - cornerSize, by + h)
        lines[8].From = Vector2.new(bx + w, by + h); lines[8].To = Vector2.new(bx + w, by + h - cornerSize)

        for i = 1, 8 do
            local line = lines[i]
            if line then
                pcall(function()
                    line.Color = color
                    line.Thickness = 0.7
                    line.Visible = true
                end)
            end
        end
    end

    local function GetFallbackBounds(part, dist)
        if not part then return nil end

        local screenPos, onScreen = WorldToScreen(part.Position)
        if not onScreen then return nil end

        -- Custom/FUST rigs sometimes have no usable visible-part bounds. Use a
        -- distance-scaled box around the tracked part instead of dropping ESP.
        local scale = math.clamp(1000 / math.max(dist or 1, 1), 0.55, 3)
        local w = 46 * scale
        local h = 76 * scale
        return { X = screenPos.X - w / 2, Y = screenPos.Y - h / 2, W = w, H = h }
    end

    local LastPlayerESPSync = 0

    local LastScavESPSync = 0
    local function SyncScavESP()
        if not Config.ESP.ShowScavs then return end
        local now = os.clock()
        if now - LastScavESPSync < 1.0 then return end
        LastScavESPSync = now

        local ok, descendants = pcall(function() return Workspace:GetDescendants() end)
        if not ok or not descendants then return end

        local created = 0
        for _, obj in ipairs(descendants) do
            if obj:IsA("Model") and not Players:GetPlayerFromCharacter(obj) then
                local hum = obj:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    if not ESPObjects[obj] then
                        pcall(CreateESP, obj, "Scav", Config.ESP.Colors.Scav, "Scav")
                        created = created + 1
                        if created >= 4 then break end
                    end
                elseif ESPObjects[obj] then
                    RemoveESP(obj)
                end
            end
        end
    end

    local function hasAnyPlayerESP()
        return Config.ESP.ShowBoxes
            or Config.ESP.ShowNames
            or Config.ESP.ShowDistance
            or Config.ESP.ShowChams
            or Config.ESP.ShowScavs
            or Config.PlayerESP.ShowHealth
            or Config.PlayerESP.ShowTracers
            or Config.PlayerESP.ShowInventoryViewer
            or Config.PlayerESP.ShowSkeleton
            or Config.PlayerESP.ShowHeadDot
            or Config.PlayerESP.ShowLookPosition
            or Config.PlayerESP.ShowLookRay
            or Config.PlayerESP.ShowAvatar
    end

    local function SyncPlayerESP()
        if not hasAnyPlayerESP() then return end
        local now = os.clock()
        if now - LastPlayerESPSync < 0.4 then return end
        LastPlayerESPSync = now

        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character and plr.Character:IsDescendantOf(Workspace) then
                local char = plr.Character
                local hum = char:FindFirstChildOfClass("Humanoid")
                if not hum or hum.Health > 0 then
                    if not ESPObjects[char] then
                        pcall(CreateESP, char, "Player", Config.ESP.Colors.Player, plr.DisplayName)
                        break
                    end
                elseif ESPObjects[char] then
                    RemoveESP(char)
                end
            end
        end
    end

    local HadAnyPlayerESP = false
    local function UpdateESP()
        -- There is no master ESP switch. Each display option and object category
        -- is checked independently below.
        local anyESP = hasAnyPlayerESP()
        if not anyESP then
            if HadAnyPlayerESP then
                HadAnyPlayerESP = false
                for _, esp in pairs(ESPObjects) do
                    pcall(hideESP, esp)
                end
            end
            return
        end
        HadAnyPlayerESP = true
        SyncPlayerESP()
        SyncScavESP()

        local vs = Camera.ViewportSize
        local tracerOrigin = Vector2.new(vs.X / 2, vs.Y)
        if Config.ESP.TracerOrigin == "Middle" then tracerOrigin = Vector2.new(vs.X / 2, vs.Y / 2)
        elseif Config.ESP.TracerOrigin == "Top" then tracerOrigin = Vector2.new(vs.X / 2, 0) end

        for instance, esp in pairs(ESPObjects) do
            pcall(function()
                if not instance or not instance.Parent then RemoveESP(instance); return end

                if esp.Type == "Scav" then
                    if not Config.ESP.ShowScavs then hideESP(esp); return end
                    local hum = instance:FindFirstChildOfClass("Humanoid")
                    if not hum or hum.Health <= 0 then RemoveESP(instance); return end
                end

                local hasPlayerVisual = (esp.Type == "Scav" and Config.ESP.ShowScavs)
                    or Config.ESP.ShowBoxes
                    or Config.ESP.ShowNames
                    or Config.ESP.ShowDistance
                    or Config.ESP.ShowChams
                    or Config.PlayerESP.ShowHealth
                    or Config.PlayerESP.ShowTracers
                    or Config.PlayerESP.ShowInventoryViewer
                    or Config.PlayerESP.ShowSkeleton
                    or Config.PlayerESP.ShowHeadDot
                    or Config.PlayerESP.ShowLookPosition
                    or Config.PlayerESP.ShowLookRay
                    or Config.PlayerESP.ShowAvatar

                if not hasPlayerVisual then hideESP(esp); return end

                local part = getNodePart(instance)
                if not part then hideESP(esp); return end

                local dist = GetDistance(part)
                if dist > Config.PlayerESP.MaxDistance then hideESP(esp); return end

                local screenPos, onScreen = WorldToScreen(part.Position)
                local boxBounds = GetScreenBounds(instance, part)
                if not boxBounds then hideESP(esp); return end

                local bx, by, w, h = boxBounds.X, boxBounds.Y, boxBounds.W, boxBounds.H
                local boxCenterX = bx + w / 2

                local boxColor = (esp.Type == "Player") and Config.ESP.Colors.PlayerBox or esp.Color
                local nameColor = (esp.Type == "Player") and Config.ESP.Colors.PlayerName or esp.Color
                local tracerColor = (esp.Type == "Player") and Config.ESP.Colors.PlayerTracer or esp.Color
                local chamsColor = (esp.Type == "Player") and Config.ESP.Colors.Chams or esp.Color

                -- Box Drawing (2D Box or Corner Box)
                local boxType = Config.ESP.BoxType
                if Config.ESP.ShowBoxes or esp.Type == "Scav" then
                    if boxType == "Corner Box" then
                        if esp.Drawings.Box then esp.Drawings.Box.Visible = false end
                        RenderCornerBox(esp, bx, by, w, h, boxColor)
                    else
                        -- Standard 2D Box (also the fallback for older saved configs)
                        for i = 1, 8 do if esp.Drawings.CornerLines[i] then esp.Drawings.CornerLines[i].Visible = false end end

                        if esp.Drawings.Box then
                            pcall(function()
                                esp.Drawings.Box.Size = Vector2.new(w, h)
                                esp.Drawings.Box.Position = Vector2.new(bx, by)
                                esp.Drawings.Box.Color = boxColor
                                esp.Drawings.Box.Thickness = 0.7
                                esp.Drawings.Box.Visible = true
                            end)
                        end
                    end
                else
                    if esp.Drawings.Box then esp.Drawings.Box.Visible = false end
                    for i = 1, 8 do if esp.Drawings.CornerLines[i] then esp.Drawings.CornerLines[i].Visible = false end end
                end

                -- Name
                if (Config.ESP.ShowNames or esp.Type == "Scav") and esp.Drawings.Name then
                    esp.Drawings.Name.Text     = esp.DisplayName
                    esp.Drawings.Name.Position = Vector2.new(boxCenterX, by - 18)
                    esp.Drawings.Name.Color    = nameColor
                    esp.Drawings.Name.Visible  = true
                elseif esp.Drawings.Name then esp.Drawings.Name.Visible = false end

                -- Avatar ESP (shows player headshot avatar icon above the name)
                local avatarSize = 24
                local nameTopY = by - 18
                if esp.Type == "Player" and Config.PlayerESP.ShowAvatar and esp.Drawings.Avatar then
                    local targetPlayer = esp.Player or Players:GetPlayerFromCharacter(instance)
                    if targetPlayer and targetPlayer.UserId and targetPlayer.UserId > 0 then
                        esp.Drawings.Avatar.Data = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(targetPlayer.UserId) .. "&w=150&h=150"
                        esp.Drawings.Avatar.Size = Vector2.new(avatarSize, avatarSize)
                        esp.Drawings.Avatar.Position = Vector2.new(boxCenterX - avatarSize / 2, nameTopY - avatarSize - 4)
                        esp.Drawings.Avatar.Color = Color3.fromRGB(255, 255, 255)
                        esp.Drawings.Avatar.Visible = true
                    else
                        esp.Drawings.Avatar.Visible = false
                    end
                elseif esp.Drawings.Avatar then
                    esp.Drawings.Avatar.Visible = false
                end

                -- Distance
                if (Config.ESP.ShowDistance or esp.Type == "Scav") and esp.Drawings.Distance then
                    esp.Drawings.Distance.Text     = string.format("[%.0f]", dist)
                    esp.Drawings.Distance.Position = Vector2.new(boxCenterX, by + h + 3)
                    esp.Drawings.Distance.Color    = Config.ESP.Colors.Distance
                    esp.Drawings.Distance.Visible  = true
                elseif esp.Drawings.Distance then esp.Drawings.Distance.Visible = false end

                -- Tracer (Player and Crate tracers remain independent; resources return above.)
                local doTracer = false
                if esp.Type == "Player" then
                    doTracer = Config.PlayerESP.ShowTracers
                elseif esp.Type == "Crate" then
                    doTracer = Config.ESP.ShowTracers
                end
                if doTracer and onScreen and esp.Drawings.Tracer then
                    esp.Drawings.Tracer.From      = tracerOrigin
                    esp.Drawings.Tracer.To        = screenPos
                    esp.Drawings.Tracer.Color     = tracerColor
                    esp.Drawings.Tracer.Thickness = (esp.Type == "Player") and 0.7 or 0.5
                    esp.Drawings.Tracer.Visible   = true
                elseif esp.Drawings.Tracer then esp.Drawings.Tracer.Visible = false end

                -- Inventory Checker panel (shows tool icons when available, or item names).
                if esp.Type == "Player" and Config.PlayerESP.ShowInventoryViewer and esp.Drawings.Inventory and esp.Drawings.InventoryBG then
                    local targetPlayer = esp.Player or Players:GetPlayerFromCharacter(instance)
                    local view = targetPlayer and BuildInventoryView(targetPlayer)
                    local icons = {}
                    local itemNames = {}
                    local seenItems = {}
                    if view then
                        if view.Equipped and view.Equipped ~= "" then
                            seenItems[view.Equipped] = true
                            table.insert(itemNames, view.Equipped)
                            table.insert(icons, (view.EquippedIcon and view.EquippedIcon ~= "") and view.EquippedIcon or ResolveItemIconByName(view.Equipped, nil))
                        end
                        for _, toolInfo in ipairs(view.Tools or {}) do
                            if #itemNames >= 6 then break end
                            if not seenItems[toolInfo.Name] then
                                seenItems[toolInfo.Name] = true
                                table.insert(itemNames, toolInfo.Name)
                                table.insert(icons, (toolInfo.Icon and toolInfo.Icon ~= "") and toolInfo.Icon or ResolveItemIconByName(toolInfo.Name, nil))
                            end
                        end
                    end

                    local themeAccent = (Library and Library.AccentColor) or Color3.fromRGB(168, 85, 247)
                    local themeBG = (Library and Library.BackgroundColor) or Color3.fromRGB(20, 20, 20)
                    local themeFont = (Library and Library.FontColor) or Color3.fromRGB(240, 240, 245)
                    local distanceOffset = Config.ESP.ShowDistance and 18 or 4

                    if #icons > 0 then
                        local iconSize = 20
                        local spacing = 4
                        local padX = 6
                        local padY = 4
                        local panelWidth = (#icons * iconSize) + ((#icons - 1) * spacing) + (padX * 2)
                        local panelHeight = iconSize + (padY * 2)
                        local panelTop = math.min(Camera.ViewportSize.Y - panelHeight - 4, by + h + distanceOffset)
                        local panelLeft = boxCenterX - panelWidth / 2

                        esp.Drawings.InventoryBG.Size = Vector2.new(panelWidth, panelHeight)
                        esp.Drawings.InventoryBG.Position = Vector2.new(panelLeft, panelTop)
                        esp.Drawings.InventoryBG.Color = themeBG
                        esp.Drawings.InventoryBG.Visible = true

                        if esp.Drawings.InventoryBorder then
                            esp.Drawings.InventoryBorder.Size = Vector2.new(panelWidth, panelHeight)
                            esp.Drawings.InventoryBorder.Position = Vector2.new(panelLeft, panelTop)
                            esp.Drawings.InventoryBorder.Color = themeAccent
                            esp.Drawings.InventoryBorder.Visible = true
                        end

                        esp.Drawings.Inventory.Visible = false

                        if esp.Drawings.InventoryIcons then
                            for i = 1, #esp.Drawings.InventoryIcons do
                                local img = esp.Drawings.InventoryIcons[i]
                                if img then
                                    local iconData = icons[i]
                                    if iconData then
                                        img.Data = iconData
                                        img.Size = Vector2.new(iconSize, iconSize)
                                        img.Position = Vector2.new(panelLeft + padX + (i - 1) * (iconSize + spacing), panelTop + padY)
                                        img.Color = Color3.fromRGB(255, 255, 255)
                                        img.Visible = true
                                    else
                                        img.Visible = false
                                    end
                                end
                            end
                        end
                    elseif #itemNames > 0 then
                        local summary = table.concat(itemNames, " | ")
                        if #summary > 42 then summary = summary:sub(1, 39) .. "..." end
                        local panelWidth = math.max(64, #summary * 6 + 14)
                        local panelHeight = 20
                        local panelTop = math.min(Camera.ViewportSize.Y - panelHeight - 4, by + h + distanceOffset)
                        local panelLeft = boxCenterX - panelWidth / 2

                        esp.Drawings.InventoryBG.Size = Vector2.new(panelWidth, panelHeight)
                        esp.Drawings.InventoryBG.Position = Vector2.new(panelLeft, panelTop)
                        esp.Drawings.InventoryBG.Color = themeBG
                        esp.Drawings.InventoryBG.Visible = true

                        if esp.Drawings.InventoryBorder then
                            esp.Drawings.InventoryBorder.Size = Vector2.new(panelWidth, panelHeight)
                            esp.Drawings.InventoryBorder.Position = Vector2.new(panelLeft, panelTop)
                            esp.Drawings.InventoryBorder.Color = themeAccent
                            esp.Drawings.InventoryBorder.Visible = true
                        end

                        esp.Drawings.Inventory.Text = summary
                        esp.Drawings.Inventory.Position = Vector2.new(boxCenterX, panelTop + 3)
                        esp.Drawings.Inventory.Color = themeFont
                        esp.Drawings.Inventory.Visible = true

                        if esp.Drawings.InventoryIcons then
                            for i = 1, #esp.Drawings.InventoryIcons do
                                if esp.Drawings.InventoryIcons[i] then
                                    esp.Drawings.InventoryIcons[i].Visible = false
                                end
                            end
                        end
                    else
                        local panelWidth = 56
                        local panelHeight = 20
                        local panelTop = math.min(Camera.ViewportSize.Y - panelHeight - 4, by + h + distanceOffset)

                        esp.Drawings.InventoryBG.Size = Vector2.new(panelWidth, panelHeight)
                        esp.Drawings.InventoryBG.Position = Vector2.new(boxCenterX - panelWidth / 2, panelTop)
                        esp.Drawings.InventoryBG.Color = themeBG
                        esp.Drawings.InventoryBG.Visible = true

                        if esp.Drawings.InventoryBorder then
                            esp.Drawings.InventoryBorder.Size = Vector2.new(panelWidth, panelHeight)
                            esp.Drawings.InventoryBorder.Position = Vector2.new(boxCenterX - panelWidth / 2, panelTop)
                            esp.Drawings.InventoryBorder.Color = themeAccent
                            esp.Drawings.InventoryBorder.Visible = true
                        end

                        esp.Drawings.Inventory.Text = "Empty"
                        esp.Drawings.Inventory.Position = Vector2.new(boxCenterX, panelTop + 3)
                        esp.Drawings.Inventory.Color = themeFont
                        esp.Drawings.Inventory.Visible = true

                        if esp.Drawings.InventoryIcons then
                            for i = 1, #esp.Drawings.InventoryIcons do
                                if esp.Drawings.InventoryIcons[i] then
                                    esp.Drawings.InventoryIcons[i].Visible = false
                                end
                            end
                        end
                    end
                elseif esp.Drawings.InventoryBG and esp.Drawings.Inventory then
                    esp.Drawings.InventoryBG.Visible = false
                    if esp.Drawings.InventoryBorder then esp.Drawings.InventoryBorder.Visible = false end
                    esp.Drawings.Inventory.Visible = false
                    if esp.Drawings.InventoryIcons then
                        for i = 1, #esp.Drawings.InventoryIcons do
                            if esp.Drawings.InventoryIcons[i] then
                                esp.Drawings.InventoryIcons[i].Visible = false
                            end
                        end
                    end
                end

                -- Health Bar
                if (esp.Type == "Player" or esp.Type == "Scav") and (Config.PlayerESP.ShowHealth or esp.Type == "Scav") then
                    local hum = instance:FindFirstChildOfClass("Humanoid")
                    if hum then
                        local maxHealth = math.max(hum.MaxHealth, 1)
                        local currentHealth = math.clamp(hum.Health, 0, maxHealth)
                        local hp = math.clamp(currentHealth / maxHealth, 0, 1)
                        local bw = 4; local bhx = bx - bw - 5

                        -- Color-coded: red < 33%, yellow 33-66%, green > 66%
                        local hpColor
                        if hp > 0.66 then
                            hpColor = Color3.fromRGB(0, 220, 60)
                        elseif hp > 0.33 then
                            hpColor = Color3.fromRGB(255, 200, 0)
                        else
                            hpColor = Color3.fromRGB(220, 30, 30)
                        end

                        if esp.Drawings.HealthBarBG then
                            esp.Drawings.HealthBarBG.Size     = Vector2.new(bw + 2, h + 2)
                            esp.Drawings.HealthBarBG.Position = Vector2.new(bhx - 1, by - 1)
                            esp.Drawings.HealthBarBG.Color    = Color3.fromRGB(15, 15, 15)
                            esp.Drawings.HealthBarBG.Visible  = true
                        end
                        if esp.Drawings.HealthBar then
                            esp.Drawings.HealthBar.Size     = Vector2.new(bw, h * hp)
                            esp.Drawings.HealthBar.Position = Vector2.new(bhx, by + h * (1 - hp))
                            esp.Drawings.HealthBar.Color    = hpColor
                            esp.Drawings.HealthBar.Visible  = true
                        end
                        if esp.Drawings.HealthText then
                            -- Center text in the bar horizontally, vertically center of full bar
                            local hpInt = math.floor(currentHealth + 0.5)
                            esp.Drawings.HealthText.Text     = tostring(hpInt)
                            esp.Drawings.HealthText.Position = Vector2.new(bhx + bw / 2, by + h / 2 - 6)
                            esp.Drawings.HealthText.Color    = hpColor
                            esp.Drawings.HealthText.Visible  = true
                        end
                    end
                else
                    if esp.Drawings.HealthBar    then esp.Drawings.HealthBar.Visible    = false end
                    if esp.Drawings.HealthBarBG  then esp.Drawings.HealthBarBG.Visible  = false end
                    if esp.Drawings.HealthText   then esp.Drawings.HealthText.Visible   = false end
                end

                -- Chams Mesh Highlight
                if esp.Highlight then
                    esp.Highlight.Enabled            = Config.ESP.ShowChams
                    esp.Highlight.FillColor          = chamsColor
                    esp.Highlight.OutlineColor       = chamsColor
                    esp.Highlight.FillTransparency   = Config.ESP.ChamsTransparency
                    esp.Highlight.OutlineTransparency= Config.ESP.OutlineTransparency
                end

                -- ---- Skeleton, Head Dot, Look Ray (Player only) ----
                if esp.Type == "Player" then
                    local head = instance:FindFirstChild("Head")
                    local hrp2 = instance:FindFirstChild("HumanoidRootPart")

                    local function toScreen(v3)
                        if not v3 then return nil end
                        local sp2, on2 = Camera:WorldToViewportPoint(v3)
                        if on2 and sp2.Z > 0 then return Vector2.new(sp2.X, sp2.Y) end
                        return nil
                    end

                    -- Compute full stickman skeleton joints for both R6 and R15 (matches stick figure in reference image)
                    local joints = {}
                    if hrp2 then
                        local isR15 = instance:FindFirstChild("UpperTorso") ~= nil
                        if isR15 then
                            local uTorso = instance:FindFirstChild("UpperTorso")
                            local lTorso = instance:FindFirstChild("LowerTorso") or uTorso
                            local lUA = instance:FindFirstChild("LeftUpperArm")
                            local lLA = instance:FindFirstChild("LeftLowerArm")
                            local lH  = instance:FindFirstChild("LeftHand")
                            local rUA = instance:FindFirstChild("RightUpperArm")
                            local rLA = instance:FindFirstChild("RightLowerArm")
                            local rH  = instance:FindFirstChild("RightHand")
                            local lUL = instance:FindFirstChild("LeftUpperLeg")
                            local lLL = instance:FindFirstChild("LeftLowerLeg")
                            local lF  = instance:FindFirstChild("LeftFoot")
                            local rUL = instance:FindFirstChild("RightUpperLeg")
                            local rLL = instance:FindFirstChild("RightLowerLeg")
                            local rF  = instance:FindFirstChild("RightFoot")

                            if uTorso then
                                joints.Neck   = toScreen(uTorso.CFrame * Vector3.new(0, uTorso.Size.Y * 0.45, 0))
                                joints.Pelvis = toScreen(lTorso.CFrame * Vector3.new(0, -lTorso.Size.Y * 0.45, 0))
                            end
                            if lUA then
                                joints.LeftShoulder = toScreen(lUA.CFrame * Vector3.new(0, lUA.Size.Y * 0.4, 0))
                                joints.LeftElbow    = toScreen(lLA and lLA.Position or (lUA.CFrame * Vector3.new(0, -lUA.Size.Y * 0.4, 0)))
                                joints.LeftHand     = toScreen(lH and lH.Position or (lLA and lLA.CFrame * Vector3.new(0, -lLA.Size.Y * 0.4, 0)))
                            end
                            if rUA then
                                joints.RightShoulder = toScreen(rUA.CFrame * Vector3.new(0, rUA.Size.Y * 0.4, 0))
                                joints.RightElbow    = toScreen(rLA and rLA.Position or (rUA.CFrame * Vector3.new(0, -rUA.Size.Y * 0.4, 0)))
                                joints.RightHand     = toScreen(rH and rH.Position or (rLA and rLA.CFrame * Vector3.new(0, -rLA.Size.Y * 0.4, 0)))
                            end
                            if lUL then
                                joints.LeftKnee = toScreen(lLL and lLL.Position or (lUL.CFrame * Vector3.new(0, -lUL.Size.Y * 0.4, 0)))
                                joints.LeftFoot = toScreen(lF and lF.Position or (lLL and lLL.CFrame * Vector3.new(0, -lLL.Size.Y * 0.4, 0)))
                            end
                            if rUL then
                                joints.RightKnee = toScreen(rLL and rLL.Position or (rUL.CFrame * Vector3.new(0, -rUL.Size.Y * 0.4, 0)))
                                joints.RightFoot = toScreen(rF and rF.Position or (rLL and rLL.CFrame * Vector3.new(0, -rLL.Size.Y * 0.4, 0)))
                            end
                        else
                            -- R6 Rig (Standard avatar in Street Life and reference image)
                            local torso = instance:FindFirstChild("Torso") or hrp2
                            local lArm  = instance:FindFirstChild("Left Arm")
                            local rArm  = instance:FindFirstChild("Right Arm")
                            local lLeg  = instance:FindFirstChild("Left Leg")
                            local rLeg  = instance:FindFirstChild("Right Leg")

                            if torso then
                                joints.Neck   = toScreen(torso.CFrame * Vector3.new(0, 0.9, 0))
                                joints.Pelvis = toScreen(torso.CFrame * Vector3.new(0, -0.9, 0))
                            end
                            if lArm then
                                joints.LeftShoulder = toScreen(torso.CFrame * Vector3.new(-1.0, 0.8, 0))
                                joints.LeftElbow    = toScreen(lArm.CFrame * Vector3.new(0, 0.05, 0))
                                joints.LeftHand     = toScreen(lArm.CFrame * Vector3.new(0, -0.85, 0))
                            end
                            if rArm then
                                joints.RightShoulder = toScreen(torso.CFrame * Vector3.new(1.0, 0.8, 0))
                                joints.RightElbow    = toScreen(rArm.CFrame * Vector3.new(0, 0.05, 0))
                                joints.RightHand     = toScreen(rArm.CFrame * Vector3.new(0, -0.85, 0))
                            end
                            if lLeg then
                                joints.LeftKnee = toScreen(lLeg.CFrame * Vector3.new(0, 0.05, 0))
                                joints.LeftFoot = toScreen(lLeg.CFrame * Vector3.new(0, -0.85, 0))
                            end
                            if rLeg then
                                joints.RightKnee = toScreen(rLeg.CFrame * Vector3.new(0, 0.05, 0))
                                joints.RightFoot = toScreen(rLeg.CFrame * Vector3.new(0, -0.85, 0))
                            end
                        end
                    end

                    -- 11 bone segments: spine, 2 arms (3 segs each), 2 legs (2 segs each)
                    local bonePairs = {
                        {"Neck", "Pelvis"},
                        {"Neck", "LeftShoulder"},
                        {"LeftShoulder", "LeftElbow"},
                        {"LeftElbow", "LeftHand"},
                        {"Neck", "RightShoulder"},
                        {"RightShoulder", "RightElbow"},
                        {"RightElbow", "RightHand"},
                        {"Pelvis", "LeftKnee"},
                        {"LeftKnee", "LeftFoot"},
                        {"Pelvis", "RightKnee"},
                        {"RightKnee", "RightFoot"},
                    }

                    local skColor = Config.ESP.Colors.Skeleton or Color3.fromRGB(255, 170, 0)
                    local lineIdx = 1
                    local skLines = esp.Drawings.SkeletonLines

                    if Config.PlayerESP.ShowSkeleton and skLines then
                        for _, pair in ipairs(bonePairs) do
                            local spA = joints[pair[1]]
                            local spB = joints[pair[2]]
                            local line = skLines[lineIdx]
                            if line then
                                if spA and spB then
                                    line.From    = spA
                                    line.To      = spB
                                    line.Color   = skColor
                                    line.Thickness = 0.8
                                    line.Visible = true
                                else
                                    line.Visible = false
                                end
                                lineIdx = lineIdx + 1
                            end
                        end
                        for i = lineIdx, #skLines do
                            if skLines[i] then skLines[i].Visible = false end
                        end
                    elseif skLines then
                        for _, l in ipairs(skLines) do if l then l.Visible = false end end
                    end

                    -- Head Circle (matches circle outline in reference image)
                    if esp.Drawings.HeadDot then
                        if Config.PlayerESP.ShowHeadDot and head then
                            local headSP, headOn = Camera:WorldToViewportPoint(head.Position)
                            if headOn and headSP.Z > 0 then
                                local topSP = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, (head.Size.Y or 1) * 0.55, 0))
                                local r = math.clamp(math.abs(headSP.Y - topSP.Y), 6, 40)
                                esp.Drawings.HeadDot.Position  = Vector2.new(headSP.X, headSP.Y)
                                esp.Drawings.HeadDot.Radius    = r
                                esp.Drawings.HeadDot.Thickness = 1
                                esp.Drawings.HeadDot.Filled    = false
                                esp.Drawings.HeadDot.Color     = Config.ESP.Colors.HeadDot or Color3.fromRGB(168, 85, 247)
                                esp.Drawings.HeadDot.Visible   = true
                            else
                                esp.Drawings.HeadDot.Visible = false
                            end
                        else
                            esp.Drawings.HeadDot.Visible = false
                        end
                    end

                    -- Look Position (short arrow pointing in face look direction)
                    local doLookPos = Config.PlayerESP.ShowLookPosition or Config.PlayerESP.ShowLookRay
                    local shaft = esp.Drawings.LookArrowShaft or esp.Drawings.LookRay
                    local barbL = esp.Drawings.LookArrowBarbL
                    local barbR = esp.Drawings.LookArrowBarbR

                    if doLookPos and head and shaft then
                        local headSP, headOn = Camera:WorldToViewportPoint(head.Position)
                        if headOn and headSP.Z > 0 then
                            local lookTip3D = head.Position + head.CFrame.LookVector * 2.8
                            local tipSP, tipOn = Camera:WorldToViewportPoint(lookTip3D)
                            if tipOn and tipSP.Z > 0 then
                                local pStart = Vector2.new(headSP.X, headSP.Y)
                                local pTip = Vector2.new(tipSP.X, tipSP.Y)
                                local delta = pTip - pStart
                                local len = delta.Magnitude

                                local col = Config.ESP.Colors.LookPosition or Config.ESP.Colors.LookRay or Color3.fromRGB(255, 65, 90)

                                if len > 3 then
                                    local u = delta.Unit
                                    local perp = Vector2.new(-u.Y, u.X)
                                    local barbSize = math.clamp(len * 0.35, 4, 9)
                                    local pBarb1 = pTip - u * barbSize + perp * (barbSize * 0.6)
                                    local pBarb2 = pTip - u * barbSize - perp * (barbSize * 0.6)

                                    shaft.From      = pStart
                                    shaft.To        = pTip
                                    shaft.Color     = col
                                    shaft.Thickness = 1.0
                                    shaft.Visible   = true

                                    if barbL then
                                        barbL.From      = pTip
                                        barbL.To        = pBarb1
                                        barbL.Color     = col
                                        barbL.Thickness = 1.0
                                        barbL.Visible   = true
                                    end
                                    if barbR then
                                        barbR.From      = pTip
                                        barbR.To        = pBarb2
                                        barbR.Color     = col
                                        barbR.Thickness = 1.0
                                        barbR.Visible   = true
                                    end
                                else
                                    shaft.Visible = false
                                    if barbL then barbL.Visible = false end
                                    if barbR then barbR.Visible = false end
                                end
                            else
                                shaft.Visible = false
                                if barbL then barbL.Visible = false end
                                if barbR then barbR.Visible = false end
                            end
                        else
                            shaft.Visible = false
                            if barbL then barbL.Visible = false end
                            if barbR then barbR.Visible = false end
                        end
                    else
                        if shaft then shaft.Visible = false end
                        if barbL then barbL.Visible = false end
                        if barbR then barbR.Visible = false end
                    end
                end
            end)
        end
    end
    RegisterConnection(Workspace.DescendantRemoving:Connect(function(obj)
        if ESPObjects[obj] then RemoveESP(obj) end
    end))

    local function setupPlayerWatcher(player)
        if not ScriptRunning or not player or player == LocalPlayer then return end
        local function onChar(char)
            if not ScriptRunning then return end
            if char then
                if hasAnyPlayerESP() then
                    pcall(CreateESP, char, "Player", Config.ESP.Colors.Player, player.DisplayName)
                end
                -- Watch for Humanoid death to remove stale ESP then re-create on next CharacterAdded
                local hum = char:FindFirstChildOfClass("Humanoid")
                if hum then
                    RegisterConnection(hum.Died:Connect(function()
                        task.wait(0.05)
                        pcall(function() RemoveESP(char) end)
                    end))
                end
            end
        end
        if player.Character then task.spawn(onChar, player.Character) end
        RegisterConnection(player.CharacterAdded:Connect(function(char)
            task.wait(0.2)
            if ScriptRunning then onChar(char) end
        end))
        RegisterConnection(player.CharacterRemoving:Connect(function(char) RemoveESP(char) end))
    end

    task.spawn(function()
        task.wait(0.25)
        for _, p in ipairs(Players:GetPlayers()) do
            if not ScriptRunning then break end
            setupPlayerWatcher(p)
            task.wait(0.05)
        end
    end)
    RegisterConnection(Players.PlayerAdded:Connect(setupPlayerWatcher))

    -- Inventory Viewer data is built on demand above; no background inventory loop
    -- is needed. Player cleanup is registered with the viewer cache.

    -- =========================================================================
    -- FREECAM (ported from FustSurvivalScript)
    -- =========================================================================
    local FreecamActive     = false
    local FreecamCFrame     = nil
    local FreecamConnection = nil
    local FreecamTracer     = nil
    local FreecamText       = nil
    local FreecamHighlight  = nil
    local FreecamYaw        = 0
    local FreecamPitch      = 0

    local function ToggleFreecam(enabled)
        local char = LocalPlayer.Character
        local hrp  = char and char:FindFirstChild("HumanoidRootPart")

        if enabled then
            if not char or not hrp then return end

            FreecamActive = true

            local camCF  = Camera.CFrame
            local lookVec = camCF.LookVector
            FreecamYaw   = math.atan2(-lookVec.X, -lookVec.Z)
            FreecamPitch = math.asin(math.clamp(lookVec.Y, -1, 1))
            FreecamCFrame = camCF

            -- Anchor the character: if airborne, wait until landing first
            pcall(function()
                local hum = char:FindFirstChildOfClass("Humanoid")
                local isAirborne = false
                if hum then
                    local st = hum:GetState()
                    isAirborne = (st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping) or (hum.FloorMaterial == Enum.Material.Air)
                end

                if isAirborne then
                    -- Wait for landing (up to 3 seconds) then anchor
                    task.spawn(function()
                        local t = 0
                        while FreecamActive and t < 3 do
                            if hum then
                                local state = hum:GetState()
                                if state == Enum.HumanoidStateType.Landed
                                or state == Enum.HumanoidStateType.Running
                                or state == Enum.HumanoidStateType.RunningNoPhysics
                                or hum.FloorMaterial ~= Enum.Material.Air then
                                    break
                                end
                            end
                            t = t + task.wait(0.05)
                        end
                        if FreecamActive and hrp and hrp.Parent then
                            hrp.Anchored = true
                        end
                    end)
                else
                    hrp.Anchored = true
                end
            end)

            UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition

            FreecamTracer = CreateDrawing("Line", {
                Thickness = 1,
                Color = Color3.fromRGB(160, 90, 255),
                Transparency = 0.9,
                Visible = true
            })

            FreecamText = CreateDrawing("Text", {
                Size = 14,
                Center = true,
                Outline = true,
                Color = Color3.fromRGB(180, 110, 255),
                Text = "Your player",
                Font = 3,
                Visible = true
            })

            pcall(function()
                FreecamHighlight = Instance.new("Highlight")
                FreecamHighlight.Name = "FreecamBodyGlow"
                FreecamHighlight.FillColor = Color3.fromRGB(160, 90, 255)
                FreecamHighlight.OutlineColor = Color3.fromRGB(255, 255, 255)
                FreecamHighlight.FillTransparency = 0.5
                FreecamHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                FreecamHighlight.Adornee = char
                FreecamHighlight.Parent = (Library and Library.ScreenGui) or getSafeUIParent()
            end)

            Camera.CameraType = Enum.CameraType.Scriptable

            FreecamConnection = RunService.RenderStepped:Connect(function(dt)
                if not FreecamActive then return end

                local delta  = UserInputService:GetMouseDelta()
                FreecamYaw   = FreecamYaw   - delta.X * (Config.Freecam.Sensitivity or 0.003)
                FreecamPitch = math.clamp(FreecamPitch - delta.Y * (Config.Freecam.Sensitivity or 0.003), -math.pi * 0.49, math.pi * 0.49)

                local rotCF = CFrame.Angles(0, FreecamYaw, 0) * CFrame.Angles(FreecamPitch, 0, 0)
                local pos   = FreecamCFrame.Position
                local speed = (Config.Freecam.Speed or 1.0) * 80 * dt
                local fwd   = rotCF.LookVector
                local right = rotCF.RightVector

                if UserInputService:IsKeyDown(Enum.KeyCode.W) then pos = pos + fwd  * speed end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then pos = pos - fwd  * speed end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then pos = pos - right * speed end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then pos = pos + right * speed end
                if UserInputService:IsKeyDown(Enum.KeyCode.E) or UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                    pos = pos + Vector3.new(0, speed, 0)
                end
                if UserInputService:IsKeyDown(Enum.KeyCode.Q) then
                    pos = pos - Vector3.new(0, speed, 0)
                end

                FreecamCFrame = CFrame.new(pos) * rotCF
                Camera.CFrame  = FreecamCFrame

                pcall(function()
                    if hrp then
                        local center2 = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
                        local sp, onScreen2 = Camera:WorldToViewportPoint(hrp.Position)
                        if FreecamTracer then
                            if onScreen2 and sp.Z > 0 then
                                FreecamTracer.From = center2
                                FreecamTracer.To   = Vector2.new(sp.X, sp.Y)
                                FreecamTracer.Visible = true
                            else
                                -- Accurate 3D directional tracer pointing towards your character off screen
                                local camCF = Camera.CFrame
                                local rel = camCF:PointToObjectSpace(hrp.Position)
                                local dir2D = Vector2.new(rel.X, -rel.Y)
                                if dir2D.Magnitude < 0.001 then
                                    dir2D = Vector2.new(0, 1)
                                else
                                    dir2D = dir2D.Unit
                                end
                                -- Extend to viewport edge along dir2D direction from center
                                local vp = Camera.ViewportSize
                                local halfW, halfH = vp.X * 0.5, vp.Y * 0.5
                                -- How many units until we hit each edge
                                local tX = (dir2D.X ~= 0) and (halfW / math.abs(dir2D.X)) or math.huge
                                local tY = (dir2D.Y ~= 0) and (halfH / math.abs(dir2D.Y)) or math.huge
                                local edgeDist = math.min(tX, tY) - 6  -- 6px margin from edge
                                FreecamTracer.From = center2
                                FreecamTracer.To   = center2 + dir2D * edgeDist
                                FreecamTracer.Visible = true
                            end
                        end
                        if FreecamText then
                            FreecamText.Text     = LocalPlayer.DisplayName
                            FreecamText.Position = Vector2.new(sp.X, sp.Y - 18)
                            FreecamText.Visible  = onScreen2 and sp.Z > 0
                        end
                    end
                end)
            end)
        else
            FreecamActive = false
            if FreecamConnection then FreecamConnection:Disconnect(); FreecamConnection = nil end
            if FreecamTracer then FreecamTracer:Remove(); FreecamTracer = nil end
            if FreecamText   then FreecamText:Remove();   FreecamText   = nil end
            if FreecamHighlight then FreecamHighlight:Destroy(); FreecamHighlight = nil end
            pcall(function()
                if hrp then hrp.Anchored = false end
            end)
            Camera.CameraType = Enum.CameraType.Custom
            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        end
    end

    local SavedLightingProps = nil
    local SavedAtmosphereProps = setmetatable({}, { __mode = "k" })
    local SavedPostEffectState = setmetatable({}, { __mode = "k" })
    local SavedTerrainDecoration = nil
    local LastWorldVisualUpdate = 0

    local function CaptureOriginalLighting()
        if SavedLightingProps or not Lighting then return end
        SavedLightingProps = {
            Ambient = Lighting.Ambient,
            OutdoorAmbient = Lighting.OutdoorAmbient,
            Brightness = Lighting.Brightness,
            ClockTime = Lighting.ClockTime,
            GlobalShadows = Lighting.GlobalShadows,
            ExposureCompensation = Lighting.ExposureCompensation,
            FogEnd = Lighting.FogEnd,
            FogStart = Lighting.FogStart,
        }
    end

    local function RestoreWorldVisuals()
        if SavedLightingProps and Lighting then
            pcall(function()
                Lighting.Ambient = SavedLightingProps.Ambient
                Lighting.OutdoorAmbient = SavedLightingProps.OutdoorAmbient
                Lighting.Brightness = SavedLightingProps.Brightness
                Lighting.ClockTime = SavedLightingProps.ClockTime
                Lighting.GlobalShadows = SavedLightingProps.GlobalShadows
                Lighting.ExposureCompensation = SavedLightingProps.ExposureCompensation
                Lighting.FogEnd = SavedLightingProps.FogEnd
                Lighting.FogStart = SavedLightingProps.FogStart
            end)
        end
        for inst, props in pairs(SavedAtmosphereProps) do
            pcall(function()
                if inst and inst.Parent then
                    inst.Density = props.Density
                    inst.Offset = props.Offset
                    inst.Haze = props.Haze
                    inst.Glare = props.Glare
                end
            end)
        end
        table.clear(SavedAtmosphereProps)
        for inst, wasEnabled in pairs(SavedPostEffectState) do
            pcall(function()
                if inst and inst.Parent then
                    inst.Enabled = wasEnabled
                end
            end)
        end
        table.clear(SavedPostEffectState)
        if SavedTerrainDecoration ~= nil then
            pcall(function()
                local terrain = Workspace:FindFirstChildOfClass("Terrain")
                if terrain and type(sethiddenproperty) == "function" then
                    sethiddenproperty(terrain, "Decoration", SavedTerrainDecoration)
                end
            end)
            SavedTerrainDecoration = nil
        end
    end

    local function UpdateWorldVisuals(force)
        if not Lighting then return end
        local now = os.clock()
        if not force and (now - LastWorldVisualUpdate) < 0.15 then return end
        LastWorldVisualUpdate = now

        local v = Config.Visual
        local anyActive = v.Fullbright or v.RemoveFog or v.NoShadows or v.CustomTime or v.CustomAmbient or v.RemovePostEffects or v.RemoveGrass
        if not anyActive then
            if SavedLightingProps then
                RestoreWorldVisuals()
                SavedLightingProps = nil
            end
            return
        end

        CaptureOriginalLighting()

        pcall(function()
            if v.Fullbright then
                Lighting.Brightness = v.Brightness or 2
                Lighting.Ambient = Color3.fromRGB(255, 255, 255)
                Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
                Lighting.GlobalShadows = false
                Lighting.ExposureCompensation = 0.2
                if not v.CustomTime then
                    Lighting.ClockTime = 14
                end
            else
                if SavedLightingProps then
                    Lighting.Brightness = SavedLightingProps.Brightness
                    Lighting.ExposureCompensation = SavedLightingProps.ExposureCompensation
                    if v.CustomAmbient then
                        Lighting.Ambient = v.AmbientColor
                        Lighting.OutdoorAmbient = v.AmbientColor
                    else
                        Lighting.Ambient = SavedLightingProps.Ambient
                        Lighting.OutdoorAmbient = SavedLightingProps.OutdoorAmbient
                    end
                    Lighting.GlobalShadows = v.NoShadows and false or SavedLightingProps.GlobalShadows
                end
            end

            if v.CustomTime then
                Lighting.ClockTime = v.TimeOfDay or 14
            elseif not v.Fullbright and SavedLightingProps then
                Lighting.ClockTime = SavedLightingProps.ClockTime
            end

            if v.NoShadows then
                Lighting.GlobalShadows = false
            end

            if v.RemoveFog then
                Lighting.FogEnd = 100000
                Lighting.FogStart = 100000
                for _, child in ipairs(Lighting:GetChildren()) do
                    if child:IsA("Atmosphere") then
                        if not SavedAtmosphereProps[child] then
                            SavedAtmosphereProps[child] = {
                                Density = child.Density,
                                Offset = child.Offset,
                                Haze = child.Haze,
                                Glare = child.Glare,
                            }
                        end
                        child.Density = 0
                        child.Offset = 0
                        child.Haze = 0
                        child.Glare = 0
                    end
                end
            else
                if SavedLightingProps then
                    Lighting.FogEnd = SavedLightingProps.FogEnd
                    Lighting.FogStart = SavedLightingProps.FogStart
                end
                for inst, props in pairs(SavedAtmosphereProps) do
                    if inst and inst.Parent then
                        inst.Density = props.Density
                        inst.Offset = props.Offset
                        inst.Haze = props.Haze
                        inst.Glare = props.Glare
                    end
                end
                table.clear(SavedAtmosphereProps)
            end

            if v.RemovePostEffects then
                for _, container in ipairs({ Lighting, Camera }) do
                    if container then
                        for _, fx in ipairs(container:GetChildren()) do
                            if fx:IsA("BlurEffect") or fx:IsA("DepthOfFieldEffect") or fx:IsA("SunRaysEffect") or fx:IsA("ColorCorrectionEffect") or fx:IsA("BloomEffect") then
                                if SavedPostEffectState[fx] == nil then
                                    SavedPostEffectState[fx] = fx.Enabled
                                end
                                fx.Enabled = false
                            end
                        end
                    end
                end
            else
                for inst, wasEnabled in pairs(SavedPostEffectState) do
                    if inst and inst.Parent then
                        inst.Enabled = wasEnabled
                    end
                end
                table.clear(SavedPostEffectState)
            end

            local terrain = Workspace:FindFirstChildOfClass("Terrain")
            if terrain and type(sethiddenproperty) == "function" then
                if v.RemoveGrass then
                    if SavedTerrainDecoration == nil and type(gethiddenproperty) == "function" then
                        local okDec, decVal = pcall(gethiddenproperty, terrain, "Decoration")
                        if okDec then SavedTerrainDecoration = decVal end
                    end
                    sethiddenproperty(terrain, "Decoration", false)
                elseif SavedTerrainDecoration ~= nil then
                    sethiddenproperty(terrain, "Decoration", SavedTerrainDecoration)
                    SavedTerrainDecoration = nil
                end
            end
        end)
    end

    -- =========================================================================
    -- 4c. AIMLOCK (CAMERA & MOUSE AIMLOCK FROM UNIVERSAL OPEN-SOURCE AIMBOT)
    -- =========================================================================
    local AimlockState = {
        TargetChar = nil,
        LastErr    = nil,
        MouseGain  = 0.6,
        LastChar   = nil,
        LastPos    = nil,
        LastAt     = 0,
        Vel        = Vector3.zero,
    }

    local function GetAimlockCenter(cam)
        if Config.Combat.Aimlock.Method == "Mouse" and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
            return UserInputService:GetMouseLocation()
        end
        return cam.ViewportSize / 2
    end

    local function IsAimlockKeyHeld()
        local aimKey = Config.Combat.Aimlock.AimKey
        if aimKey == "Always" or (UserInputService.TouchEnabled and not UserInputService.MouseEnabled) then
            return true
        end
        if UserInputService:GetFocusedTextBox() then return false end
        if aimKey == "Left Mouse" then
            return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
        elseif aimKey == "Custom Key" then
            local bindName = Config.Combat.Aimlock.BindKey
            local ok, keyCode = pcall(function() return Enum.KeyCode[bindName] end)
            return ok and keyCode ~= nil and UserInputService:IsKeyDown(keyCode)
        end
        return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    end

    local function GetAimlockScreenGap(cam, pos, center)
        local sp, onScreen = cam:WorldToViewportPoint(pos)
        if not onScreen or sp.Z <= 0 then return nil end
        return (Vector2.new(sp.X, sp.Y) - center).Magnitude
    end

    local function GetAimlockPart(character, cam, center)
        if not character then return nil end
        local choice = Config.Combat.Aimlock.TargetPart or "Head"
        if choice ~= "Random" then
            local exact = character:FindFirstChild(choice)
            if exact and exact:IsA("BasePart") then return exact end
        end
        local parts = GetSilentAimParts(character)
        if choice == "Random" and #parts > 0 then
            local best, bestGap
            for _, p in ipairs(parts) do
                if p.Parent then
                    local gap = GetAimlockScreenGap(cam, p.Position, center)
                    if gap and (not bestGap or gap < bestGap) then
                        best, bestGap = p, gap
                    end
                end
            end
            return best or parts[1]
        end
        return character:FindFirstChild("Head")
            or character:FindFirstChild("HumanoidRootPart")
            or parts[1]
    end

    local function IsAimlockTargetValid(character, player)
        if not character or not character.Parent or character == (LocalPlayer and LocalPlayer.Character) then
            return false
        end
        if LocalPlayer and LocalPlayer.Character and character:IsDescendantOf(LocalPlayer.Character) then
            return false
        end
        if not character:IsDescendantOf(Workspace) then return false end
        local hum = character:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then
            return false
        end
        if Config.Combat.Aimlock.IgnoreTeammates and IsSilentAimFriendly(character, player) then
            return false
        end
        return true
    end

    local function PickAimlockTarget(cam, center)
        local aimFOV = Config.Combat.Aimlock.FOV or 120
        local found = {}

        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and IsAimlockTargetValid(plr.Character, plr) then
                local part = GetAimlockPart(plr.Character, cam, center)
                local gap = part and part.Parent and GetAimlockScreenGap(cam, part.Position, center)
                if gap and gap <= aimFOV then
                    table.insert(found, { char = plr.Character, part = part, gap = gap })
                end
            end
        end

        if Config.Combat.Aimlock.TargetNPCs then
            for _, model in ipairs(GetSilentAimNPCs()) do
                if IsAimlockTargetValid(model, nil) then
                    local part = GetAimlockPart(model, cam, center)
                    local gap = part and part.Parent and GetAimlockScreenGap(cam, part.Position, center)
                    if gap and gap <= aimFOV then
                        table.insert(found, { char = model, part = part, gap = gap })
                    end
                end
            end
        end

        table.sort(found, function(a, b) return a.gap < b.gap end)
        for _, hit in ipairs(found) do
            if not Config.Combat.Aimlock.VisibilityCheck or IsSilentAimVisible(hit.part, hit.char, true) then
                return hit.char, hit.part
            end
        end
        return nil, nil
    end

    local function KeepAimlockTarget(character, cam, center)
        local plr = character and Players:GetPlayerFromCharacter(character) or nil
        if not IsAimlockTargetValid(character, plr) then return nil end
        local part = GetAimlockPart(character, cam, center)
        if not part or not part.Parent then return nil end
        if Config.Combat.Aimlock.Sticky then return part end
        local gap = GetAimlockScreenGap(cam, part.Position, center)
        if not gap or gap > (Config.Combat.Aimlock.FOV or 120) then return nil end
        if Config.Combat.Aimlock.VisibilityCheck and not IsSilentAimVisible(part, character, true) then
            return nil
        end
        return part
    end

    local function AimlockCamera(cam, point, dt)
        local cf = cam.CFrame
        local offset = point - cf.Position
        if offset.Magnitude < 0.1 then return end
        local dir = offset.Unit
        if Config.Combat.Aimlock.Smooth then
            local a = 1 - math.exp(-dt * 60 / math.max(Config.Combat.Aimlock.Smoothness or 5, 1))
            dir = cf.LookVector:Lerp(dir, a)
            if dir.Magnitude < 1e-3 then return end
            dir = dir.Unit
        end
        cam.CFrame = CFrame.lookAt(cf.Position, cf.Position + dir)
    end

    local function AimlockMouse(cam, point, center)
        local sp, onScreen = cam:WorldToViewportPoint(point)
        if sp.Z <= 0 then return end
        local err = Vector2.new(sp.X, sp.Y) - center
        if AimlockState.LastErr then
            local flipped = (err.X * AimlockState.LastErr.X < 0 and math.abs(err.X) > 3)
                or (err.Y * AimlockState.LastErr.Y < 0 and math.abs(err.Y) > 3)
            if flipped then
                AimlockState.MouseGain = math.max(AimlockState.MouseGain * 0.7, 0.05)
            elseif err.Magnitude > 20 then
                AimlockState.MouseGain = math.min(AimlockState.MouseGain * 1.03, 1)
            end
        end
        AimlockState.LastErr = err
        local gain = Config.Combat.Aimlock.Smooth
            and AimlockState.MouseGain / math.max(Config.Combat.Aimlock.Smoothness or 5, 1) * 2
            or AimlockState.MouseGain
        local move = err * math.min(gain, 1)
        if move.Magnitude < 0.5 or (not onScreen and err.Magnitude > 4000) then return end
        mousemoverel(move.X, move.Y)
    end

    local function StepAimlock(dt)
        if not ScriptRunning or not Config.Combat.Aimlock.Enabled or FreecamActive then
            AimlockState.TargetChar = nil
            AimlockState.LastErr = nil
            return
        end
        if not IsAimlockKeyHeld() then
            AimlockState.TargetChar = nil
            AimlockState.LastErr = nil
            return
        end

        local cam = Workspace.CurrentCamera or Camera
        if not cam then return end
        local center = GetAimlockCenter(cam)

        local char = AimlockState.TargetChar
        local part = KeepAimlockTarget(char, cam, center)
        if not part then
            char, part = PickAimlockTarget(cam, center)
            AimlockState.LastErr = nil
        end

        AimlockState.TargetChar = char
        if not char or not part then return end

        if char ~= AimlockState.LastChar then
            AimlockState.LastChar = char
            AimlockState.LastPos = nil
            AimlockState.Vel = Vector3.zero
        end

        local now = os.clock()
        local pos = part.Position
        if AimlockState.LastPos then
            local elapsed = now - AimlockState.LastAt
            if elapsed > 0.004 and elapsed < 0.5 then
                local measured = (pos - AimlockState.LastPos) / elapsed
                AimlockState.Vel = AimlockState.Vel:Lerp(measured, 0.3)
            end
        end
        AimlockState.LastPos = pos
        AimlockState.LastAt = now

        local vel = part.AssemblyLinearVelocity
        if vel.Magnitude <= 0.5 then
            vel = AimlockState.Vel or Vector3.zero
        end

        local point = pos
        local pred = Config.Combat.Aimlock.Prediction or 0
        if pred > 0 and vel.Magnitude < 1000 then
            point = point + vel * pred
        end

        local method = Config.Combat.Aimlock.Method
        if method == "Mouse" and type(mousemoverel) == "function" then
            AimlockMouse(cam, point, center)
        elseif method == "Hybrid" and type(mousemoverel) == "function" and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
            AimlockMouse(cam, point, center)
        elseif method == "CFrame" then
            local cf = cam.CFrame
            if (point - cf.Position).Magnitude >= 0.1 then
                cam.CFrame = CFrame.lookAt(cf.Position, point)
            end
        else
            AimlockCamera(cam, point, dt)
        end
    end

    pcall(function()
        RunService:BindToRenderStep("MelancholyAimlock", Enum.RenderPriority.Camera.Value + 1, function(dt)
            if ScriptRunning then
                pcall(StepAimlock, dt)
            end
        end)
    end)

    local AimlockFOVCache = { Target = nil, Expire = 0, Visible = nil, VisibleExpire = 0 }

    local function GetCachedAimlockFOVTarget(center)
        if not Config.Combat.Aimlock.ShowFOV or not Camera then return nil, nil end
        local now = tick()
        if now < AimlockFOVCache.Expire then
            return AimlockFOVCache.Target, AimlockFOVCache.Visible
        end

        local aimFOV = Config.Combat.Aimlock.FOV or 120
        local bestPart, bestChar, bestScore = nil, nil, math.huge
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and IsAimlockTargetValid(plr.Character, plr) then
                local part = GetAimlockPart(plr.Character, Camera, center)
                if part and part.Parent then
                    local gap = GetAimlockScreenGap(Camera, part.Position, center)
                    if gap and gap <= aimFOV and gap < bestScore then
                        bestPart, bestChar, bestScore = part, plr.Character, gap
                    end
                end
            end
        end

        if not bestPart and Config.Combat.Aimlock.TargetNPCs then
            for _, model in ipairs(GetSilentAimNPCs()) do
                if IsAimlockTargetValid(model, nil) then
                    local part = GetAimlockPart(model, Camera, center)
                    if part and part.Parent then
                        local gap = GetAimlockScreenGap(Camera, part.Position, center)
                        if gap and gap <= aimFOV and gap < bestScore then
                            bestPart, bestChar, bestScore = part, model, gap
                        end
                    end
                end
            end
        end

        AimlockFOVCache.Target = bestPart and { Part = bestPart, Character = bestChar } or nil
        AimlockFOVCache.Expire = now + 0.08
        if AimlockFOVCache.Target and now >= AimlockFOVCache.VisibleExpire then
            AimlockFOVCache.Visible = IsSilentAimVisible(AimlockFOVCache.Target.Part, AimlockFOVCache.Target.Character, true)
            AimlockFOVCache.VisibleExpire = now + 0.15
        elseif not AimlockFOVCache.Target then
            AimlockFOVCache.Visible = nil
            AimlockFOVCache.VisibleExpire = 0
        end
        return AimlockFOVCache.Target, AimlockFOVCache.Visible
    end

    local function UpdateAimlockTracer(origin)
        if not AimlockTracer then return end
        if not Config.Combat.Aimlock.ShowFOV then
            AimlockTracer.Visible = false
            return
        end

        local target, isVisible = GetCachedAimlockFOVTarget(origin)
        if not target or not target.Part or not target.Part.Parent or not target.Character then
            AimlockTracer.Visible = false
            return
        end

        local screenPos, onScreen = WorldToScreen(target.Part.Position)
        if not onScreen then
            AimlockTracer.Visible = false
            return
        end

        if isVisible == nil then
            isVisible = IsSilentAimVisible(target.Part, target.Character, true)
        end

        AimlockTracer.Thickness = 0.7
        AimlockTracer.ZIndex = 15
        AimlockTracer.Color = isVisible and Color3.fromRGB(0, 255, 0) or Color3.fromRGB(255, 0, 0)
        AimlockTracer.From = origin
        AimlockTracer.To = screenPos
        AimlockTracer.Visible = true
    end

    -- =========================================================================
    -- RUNTIME RENDER CALLS FOR THE INCLUDED FEATURES
    -- =========================================================================
    RegisterConnection(RunService.RenderStepped:Connect(function()
        if not ScriptRunning then return end

        Camera = Workspace.CurrentCamera or Camera
        if not Camera then return end

        UpdateWorldVisuals(false)

        if Config.PlayerMods.FOVChanger and Camera then
            Camera.FieldOfView = Config.PlayerMods.FOVValue
        end

        local vs = Camera.ViewportSize
        local center = Vector2.new(vs.X / 2, vs.Y / 2)
        -- FOV circle always tracks the actual mouse position
        local fovCenter = center
        local mp = UserInputService:GetMouseLocation()
        if mp and mp.X > 0 and mp.Y > 0 and mp.X <= vs.X and mp.Y <= vs.Y then
            fovCenter = mp
        end

        if FOVCircle then
            FOVCircle.Position = fovCenter
            FOVCircle.Radius   = Config.Combat.FOV
            FOVCircle.Color    = Config.Combat.FOVColor
            FOVCircle.Visible  = Config.Combat.ShowFOV == true
            pcall(function()
                FOVCircle.Thickness = 0.5
                FOVCircle.Filled = false
            end)
        end

        local aimlockCenter = GetAimlockCenter(Camera)
        if AimlockFOVCircle then
            AimlockFOVCircle.Position = aimlockCenter
            AimlockFOVCircle.Radius   = Config.Combat.Aimlock.FOV or 120
            AimlockFOVCircle.Color    = Config.Combat.Aimlock.FOVColor or Color3.fromRGB(255, 255, 255)
            AimlockFOVCircle.Visible  = Config.Combat.Aimlock.ShowFOV == true
            pcall(function()
                AimlockFOVCircle.Thickness = 0.5
                AimlockFOVCircle.Filled = false
            end)
        end

        if AimlockFOVVisibleText then
            local alTarget, alVisible = GetCachedAimlockFOVTarget(aimlockCenter)
            if Config.Combat.Aimlock.ShowFOV and alTarget and alTarget.Part and alTarget.Part.Parent and alTarget.Character then
                AimlockFOVVisibleText.Position = Vector2.new(aimlockCenter.X, aimlockCenter.Y + (Config.Combat.Aimlock.FOV or 120) + 6)
                if alVisible then
                    AimlockFOVVisibleText.Text  = "Visible"
                    AimlockFOVVisibleText.Color = Color3.fromRGB(0, 255, 0)
                else
                    AimlockFOVVisibleText.Text  = "Not Visible"
                    AimlockFOVVisibleText.Color = Color3.fromRGB(255, 0, 0)
                end
                AimlockFOVVisibleText.Visible = true
            else
                AimlockFOVVisibleText.Visible = false
            end
        end

        if FOVVisibleText then
            local fovTarget, fovVisible = GetCachedFOVTarget()
            if Config.Combat.ShowFOV and Config.Combat.SilentAim.VisibilityCheck and fovTarget and fovTarget.Part and fovTarget.Part.Parent and fovTarget.Character then
                FOVVisibleText.Position = Vector2.new(fovCenter.X, fovCenter.Y + Config.Combat.FOV + 6)
                if fovVisible then
                    FOVVisibleText.Text  = "Visible"
                    FOVVisibleText.Color = Color3.fromRGB(0, 255, 0)
                else
                    FOVVisibleText.Text  = "Not Visible"
                    FOVVisibleText.Color = Color3.fromRGB(255, 0, 0)
                end
                FOVVisibleText.Visible = true
            else
                FOVVisibleText.Visible = false
            end
        end

        UpdateESP()
        UpdateSilentAimTracer(fovCenter)
        UpdateAimlockTracer(aimlockCenter)
        if (tick() % 0.2) < 0.03 then
            UpdateGunChams()
            UpdateArmChams()
        end
    end))

    -- =========================================================================
    -- UI CALLBACKS: COMBAT TAB
    -- =========================================================================
    Tabs.ESP = Tabs.Visuals
    Tabs.GunMods = Tabs.GunMods or (Window and Window:AddTab("Gun Mods")) or Tabs.Combat
    Tabs.Player = Tabs.Player or (Window and Window:AddTab("Player")) or Tabs.Visuals

    do
        local FOVBox = Tabs.Combat:AddLeftGroupbox('Silent Aim and Aimlock')

    -- 1. Silent Aim toggle at the top
    FOVBox:AddToggle('SilentAimTog', {
        Text = 'Silent Aim', Default = Config.Combat.SilentAim.Enabled,
        Tooltip = 'Redirects camera viewport rays or workspace raycasts to the target inside the FOV circle.',
        Callback = function(v)
            Config.Combat.SilentAim.Enabled = v
            if v then
                local ok, hookError = InstallSilentAimHook()
                if not ok then
                    Library:Notify('Silent Aim unavailable: ' .. tostring(hookError), 5)
                    Config.Combat.SilentAim.Enabled = false
                end
            else
                SilentAimCache.Target = nil
                SilentAimCache.Expire = 0
                table.clear(SilentAimRandom)
                UninstallSilentAimHook()
            end
        end
    })

    FOVBox:AddDropdown('SilentAimMethod', {
        Values = { 'Camera', 'Raycast' },
        Default = 1,
        Multi = false,
        Text = 'Silent Aim Method',
        Tooltip = 'Interception method: Camera (viewport rays) or Raycast (Workspace raycasts).',
        Callback = function(v)
            Config.Combat.SilentAim.Method = v
        end
    })

    -- 2. FOV Circle toggle under it (removed "Show", with inline color picker)
    FOVBox:AddToggle('ShowFOV', {
        Text = 'FOV Circle', Default = Config.Combat.ShowFOV,
        Tooltip = 'Also used as the Silent Aim targeting radius.',
        Callback = function(v)
            Config.Combat.ShowFOV = v
            if not v then
                FOVTargetCache.Target = nil
                FOVTargetCache.Expire = 0
                FOVTargetCache.Visible = nil
                FOVTargetCache.VisibleExpire = 0
                if FOVVisibleText then FOVVisibleText.Visible = false end
                if SilentAimTracer then SilentAimTracer.Visible = false end
            end
        end
    }):AddColorPicker('FOVCol', {
        Default = Config.Combat.FOVColor, Title = 'FOV Color',
        Callback = function(c) Config.Combat.FOVColor = c end
    })

    -- 3. Visible check under it
    FOVBox:AddToggle('SilentAimVis', {
        Text = 'Visible Check', Default = Config.Combat.SilentAim.VisibilityCheck,
        Tooltip = 'Only locks onto targets that are actually visible from the camera (bypassed when Wallbang is enabled).',
        Callback = function(v)
            Config.Combat.SilentAim.VisibilityCheck = v
            if not v and FOVVisibleText then
                FOVVisibleText.Visible = false
            end
        end
    })

    FOVBox:AddSlider('FOVSize', {
        Text = 'FOV Radius (Aim + Circle)', Default = Config.Combat.FOV,
        Min = 30, Max = 400, Rounding = 0, Compact = false,
        Callback = function(v) Config.Combat.FOV = v end
    })

    FOVBox:AddDropdown('SilentAimPart', {
        Values = SilentAimPartOptions,
        Default = 1, Multi = false, Text = 'Silent Aim Hit Part',
        Tooltip = 'Random selects a new visible hit part every 0.35 seconds.',
        Callback = function(v)
            Config.Combat.SilentAim.TargetPart = v
            SilentAimCache.Target = nil
            SilentAimCache.Expire = 0
            table.clear(SilentAimRandom)
        end
    })

    FOVBox:AddToggle('SilentAimTeam', {
        Text = 'Ignore Teammates', Default = Config.Combat.SilentAim.IgnoreTeammates,
        Callback = function(v) Config.Combat.SilentAim.IgnoreTeammates = v end
    })

    FOVBox:AddDivider()

    FOVBox:AddToggle('AimlockTog', {
        Text = 'Aimlock', Default = Config.Combat.Aimlock.Enabled,
        Tooltip = 'Locks camera or mouse onto the closest target inside the Aimlock FOV circle while holding the aimlock key.',
        Callback = function(v)
            Config.Combat.Aimlock.Enabled = v
            if not v then
                AimlockState.TargetChar = nil
                AimlockState.LastErr = nil
            end
        end
    })

    FOVBox:AddToggle('AimlockShowFOV', {
        Text = 'Aimlock FOV Circle', Default = Config.Combat.Aimlock.ShowFOV,
        Tooltip = 'Shows the Aimlock targeting radius circle.',
        Callback = function(v)
            Config.Combat.Aimlock.ShowFOV = v
            if not v then
                AimlockFOVCache.Target = nil
                AimlockFOVCache.Expire = 0
                AimlockFOVCache.Visible = nil
                AimlockFOVCache.VisibleExpire = 0
                if AimlockFOVVisibleText then AimlockFOVVisibleText.Visible = false end
                if AimlockTracer then AimlockTracer.Visible = false end
            end
        end
    }):AddColorPicker('AimlockFOVCol', {
        Default = Config.Combat.Aimlock.FOVColor, Title = 'Aimlock FOV Color',
        Callback = function(c) Config.Combat.Aimlock.FOVColor = c end
    })

    FOVBox:AddSlider('AimlockFOVSize', {
        Text = 'Aimlock FOV Radius', Default = Config.Combat.Aimlock.FOV,
        Min = 30, Max = 400, Rounding = 0, Compact = false,
        Callback = function(v) Config.Combat.Aimlock.FOV = v end
    })

    FOVBox:AddDropdown('AimlockMethod', {
        Values = { 'Camera', 'Mouse', 'CFrame', 'Hybrid' },
        Default = 1,
        Multi = false,
        Text = 'Aimlock Method',
        Callback = function(v)
            Config.Combat.Aimlock.Method = v
        end
    })

    FOVBox:AddDropdown('AimlockKeyMode', {
        Values = { 'Right Mouse', 'Left Mouse', 'Always', 'Custom Key' },
        Default = 1,
        Multi = false,
        Text = 'Aimlock Key',
        Callback = function(v)
            Config.Combat.Aimlock.AimKey = v
        end
    })

    FOVBox:AddLabel('Custom Aimlock Key'):AddKeyPicker('AimlockCustomKey', {
        Default = Config.Combat.Aimlock.BindKey or 'Q',
        SyncToggleState = false,
        Mode = 'Hold',
        Text = 'Aimlock Custom Key',
        NoUI = true,
        ChangedCallback = function(newKey)
            if newKey and newKey.Name then
                Config.Combat.Aimlock.BindKey = newKey.Name
            end
        end
    })

    FOVBox:AddDropdown('AimlockPart', {
        Values = SilentAimPartOptions,
        Default = 1,
        Multi = false,
        Text = 'Aimlock Hit Part',
        Callback = function(v)
            Config.Combat.Aimlock.TargetPart = v
        end
    })

    FOVBox:AddToggle('AimlockSticky', {
        Text = 'Sticky Aim', Default = Config.Combat.Aimlock.Sticky,
        Tooltip = 'Keeps tracking the locked target even if it leaves the FOV circle.',
        Callback = function(v) Config.Combat.Aimlock.Sticky = v end
    })

    FOVBox:AddToggle('AimlockSmooth', {
        Text = 'Smooth Aim', Default = Config.Combat.Aimlock.Smooth,
        Callback = function(v) Config.Combat.Aimlock.Smooth = v end
    })

    FOVBox:AddSlider('AimlockSmoothness', {
        Text = 'Aimlock Smoothness', Default = Config.Combat.Aimlock.Smoothness,
        Min = 1, Max = 20, Rounding = 0, Compact = false,
        Callback = function(v) Config.Combat.Aimlock.Smoothness = v end
    })

    FOVBox:AddToggle('AimlockVis', {
        Text = 'Aimlock Visible Check', Default = Config.Combat.Aimlock.VisibilityCheck,
        Callback = function(v) Config.Combat.Aimlock.VisibilityCheck = v end
    })

    FOVBox:AddToggle('AimlockTeam', {
        Text = 'Aimlock Ignore Teammates', Default = Config.Combat.Aimlock.IgnoreTeammates,
        Callback = function(v) Config.Combat.Aimlock.IgnoreTeammates = v end
    })

    -- -------------------------------------------------------------------------
    -- Combat Tab: Wallbang (Right Groupbox)
    -- -------------------------------------------------------------------------
    local WallbangBox = Tabs.Combat:AddRightGroupbox('Wallbang')

    WallbangBox:AddToggle('WallbangTog', {
        Text = 'Enable Wallbang',
        Default = Config.Combat.Wallbang,
        Tooltip = 'Allows weapon bullets and raycasts to penetrate walls and obstacles to hit targets.',
        Callback = function(v)
            Config.Combat.Wallbang = v
            if v then
                local ok, hookError = InstallWallbangHook()
                if not ok then
                    Library:Notify('Wallbang unavailable: ' .. tostring(hookError), 5)
                    Config.Combat.Wallbang = false
                else
                    Library:Notify('Wallbang enabled', 3)
                end
            else
                UninstallWallbangHook()
            end
        end
    }):AddKeyPicker('WallbangKey', {
        Default = 'None',
        SyncToggleState = true,
        Mode = 'Toggle',
        Text = 'Wallbang Toggle',
        NoUI = false
    })

    WallbangBox:AddSlider('WallbangPenetration', {
        Text = 'Max Wall Penetrations',
        Default = Config.Combat.WallbangPenetration or 10,
        Min = 1,
        Max = 30,
        Rounding = 0,
        Compact = false,
        Tooltip = 'Maximum number of walls/surfaces a bullet can penetrate to reach a target.',
        Callback = function(v)
            Config.Combat.WallbangPenetration = v
        end
    })

    WallbangBox:AddToggle('WallbangNPCs', {
        Text = 'Target NPCs',
        Default = Config.Combat.WallbangNPCs or false,
        Tooltip = 'Allows wallbang to also penetrate towards NPCs behind walls.',
        Callback = function(v)
            Config.Combat.WallbangNPCs = v
        end
    })
    end

    -- -------------------------------------------------------------------------
    -- TAB 2: VISUALS (Player ESP & Screen Overlays)
    -- -------------------------------------------------------------------------
    do
    local PlayerBox = Tabs.Visuals:AddLeftGroupbox('Player ESP')

    PlayerBox:AddToggle('ShowBoxesTog', {
        Text = 'Show Boxes', Default = Config.ESP.ShowBoxes,
        Callback = function(v) Config.ESP.ShowBoxes = v end
    }):AddColorPicker('PlayerBoxCol', {
        Default = Config.ESP.Colors.PlayerBox, Title = 'Box Color',
        Callback = function(c) Config.ESP.Colors.PlayerBox = c end
    })

    PlayerBox:AddDropdown('BoxTypeDrop', {
        Values = {'2D Box', 'Corner Box'}, Default = 1, Multi = false,
        Text = 'Box Style',
        Callback = function(v) Config.ESP.BoxType = (v == "Corner Box") and "Corner Box" or "2D Box" end
    })

    PlayerBox:AddToggle('ShowNamesTog', {
        Text = 'Show Names', Default = Config.ESP.ShowNames,
        Callback = function(v) Config.ESP.ShowNames = v end
    }):AddColorPicker('PlayerNameCol', {
        Default = Config.ESP.Colors.PlayerName, Title = 'Name Color',
        Callback = function(c) Config.ESP.Colors.PlayerName = c end
    })

    PlayerBox:AddToggle('ShowDistTog', {
        Text = 'Show Distance', Default = Config.ESP.ShowDistance,
        Callback = function(v) Config.ESP.ShowDistance = v end
    }):AddColorPicker('PlayerDistanceCol', {
        Default = Config.ESP.Colors.Distance, Title = 'Distance Color',
        Callback = function(c) Config.ESP.Colors.Distance = c end
    })

    PlayerBox:AddToggle('ShowHealthTog', {
        Text = 'Show Health Bar', Default = Config.PlayerESP.ShowHealth,
        Callback = function(v) Config.PlayerESP.ShowHealth = v end
    }):AddColorPicker('PlayerHealthCol', {
        Default = Config.ESP.Colors.Health, Title = 'Health Color',
        Callback = function(c) Config.ESP.Colors.Health = c end
    })

    PlayerBox:AddToggle('ShowTracersTog', {
        Text = 'Show Player Tracers', Default = Config.PlayerESP.ShowTracers,
        Callback = function(v) Config.PlayerESP.ShowTracers = v end
    }):AddColorPicker('PlayerTracerCol', {
        Default = Config.ESP.Colors.PlayerTracer, Title = 'Player Tracer Color',
        Callback = function(c) Config.ESP.Colors.PlayerTracer = c end
    })

    PlayerBox:AddDropdown('TracerOriginDrop', {
        Values = {'Bottom', 'Middle', 'Top'}, Default = 1, Multi = false,
        Text = 'Tracer Origin', Callback = function(v) Config.ESP.TracerOrigin = v end
    })

    PlayerBox:AddToggle('ShowChamsTog', {
        Text = 'Enable Player Chams', Default = Config.ESP.ShowChams,
        Callback = function(v) Config.ESP.ShowChams = v end
    }):AddColorPicker('PlayerChamsCol', {
        Default = Config.ESP.Colors.Chams, Title = 'Chams Color',
        Callback = function(c) Config.ESP.Colors.Chams = c end
    })

    PlayerBox:AddSlider('ChamsTransparency', {
        Text = 'Chams Transparency', Default = Config.ESP.ChamsTransparency,
        Min = 0.0, Max = 1.0, Rounding = 2, Compact = false,
        Callback = function(v) Config.ESP.ChamsTransparency = v end
    })

    PlayerBox:AddToggle('ShowSkeletonTog', {
        Text = 'Show Skeleton', Default = Config.PlayerESP.ShowSkeleton,
        Callback = function(v) Config.PlayerESP.ShowSkeleton = v end
    }):AddColorPicker('PlayerSkeletonCol', {
        Default = Config.ESP.Colors.Skeleton, Title = 'Skeleton Color',
        Callback = function(c) Config.ESP.Colors.Skeleton = c end
    })

    PlayerBox:AddToggle('ShowHeadDotTog', {
        Text = 'Show Head Dot', Default = Config.PlayerESP.ShowHeadDot,
        Callback = function(v) Config.PlayerESP.ShowHeadDot = v end
    }):AddColorPicker('PlayerHeadDotCol', {
        Default = Config.ESP.Colors.HeadDot, Title = 'Head Dot Color',
        Callback = function(c) Config.ESP.Colors.HeadDot = c end
    })

    PlayerBox:AddToggle('ShowLookRayTog', {
        Text = 'Look Position', Default = Config.PlayerESP.ShowLookPosition,
        Callback = function(v)
            Config.PlayerESP.ShowLookPosition = v
            Config.PlayerESP.ShowLookRay = v
        end
    }):AddColorPicker('PlayerLookRayCol', {
        Default = Config.ESP.Colors.LookPosition or Config.ESP.Colors.LookRay, Title = 'Look Position Color',
        Callback = function(c)
            Config.ESP.Colors.LookPosition = c
            Config.ESP.Colors.LookRay = c
        end
    })

    PlayerBox:AddToggle('ShowAvatarTog', {
        Text = 'Show Avatar', Default = Config.PlayerESP.ShowAvatar,
        Tooltip = 'Displays player headshot avatar icon above their name.',
        Callback = function(v) Config.PlayerESP.ShowAvatar = v end
    })

    PlayerBox:AddToggle('ShowScavsTog', {
        Text = 'Scav ESP', Default = Config.ESP.ShowScavs,
        Tooltip = 'Highlights NPCs / Scavs with boxes, health, and distance.',
        Callback = function(v) Config.ESP.ShowScavs = v end
    }):AddColorPicker('ScavESPCol', {
        Default = Config.ESP.Colors.Scav, Title = 'Scav ESP Color',
        Callback = function(c)
            Config.ESP.Colors.Scav = c
            for _, esp in pairs(ESPObjects) do
                if esp.Type == "Scav" then esp.Color = c end
            end
        end
    })

    PlayerBox:AddToggle('InventoryViewer', {
        Text = 'Inventory Checker', Default = Config.PlayerESP.ShowInventoryViewer,
        Tooltip = 'Shows replicated items & weapons above each player.',
        Callback = function(v) Config.PlayerESP.ShowInventoryViewer = v end
    })

    PlayerBox:AddSlider('MaxDistPlayer', {
        Text = 'Max Render Distance (m)', Default = Config.PlayerESP.MaxDistance,
        Min = 50, Max = 5000, Rounding = 0, Compact = false,
        Callback = function(v) Config.PlayerESP.MaxDistance = v end
    })

    local WorldVisualsBox = Tabs.Visuals:AddRightGroupbox('World & Visual Effects')

    WorldVisualsBox:AddToggle('FullbrightTog', {
        Text = 'Fullbright', Default = Config.Visual.Fullbright,
        Tooltip = 'Removes darkness and illuminates the entire map.',
        Callback = function(v)
            Config.Visual.Fullbright = v
            UpdateWorldVisuals(true)
        end
    })

    WorldVisualsBox:AddSlider('FullbrightBrightness', {
        Text = 'Fullbright Brightness', Default = Config.Visual.Brightness,
        Min = 0.5, Max = 5.0, Rounding = 1, Compact = false,
        Callback = function(v)
            Config.Visual.Brightness = v
            UpdateWorldVisuals(true)
        end
    })

    WorldVisualsBox:AddToggle('RemoveFogTog', {
        Text = 'Remove Fog', Default = Config.Visual.RemoveFog,
        Tooltip = 'Clears distance fog and atmospheric haze.',
        Callback = function(v)
            Config.Visual.RemoveFog = v
            UpdateWorldVisuals(true)
        end
    })

    WorldVisualsBox:AddToggle('NoShadowsTog', {
        Text = 'No Shadows', Default = Config.Visual.NoShadows,
        Tooltip = 'Disables global world shadows for cleaner visibility.',
        Callback = function(v)
            Config.Visual.NoShadows = v
            UpdateWorldVisuals(true)
        end
    })

    WorldVisualsBox:AddToggle('RemovePostEffectsTog', {
        Text = 'Remove Blur & Glare', Default = Config.Visual.RemovePostEffects,
        Tooltip = 'Disables blur, depth of field, sun rays, bloom, and color tint effects.',
        Callback = function(v)
            Config.Visual.RemovePostEffects = v
            UpdateWorldVisuals(true)
        end
    })

    WorldVisualsBox:AddToggle('RemoveGrassTog', {
        Text = 'Remove Grass', Default = Config.Visual.RemoveGrass,
        Tooltip = 'Hides terrain grass decoration for clearer ground sightlines.',
        Callback = function(v)
            Config.Visual.RemoveGrass = v
            UpdateWorldVisuals(true)
        end
    })

    WorldVisualsBox:AddDivider()

    WorldVisualsBox:AddToggle('CustomTimeTog', {
        Text = 'Custom Time of Day', Default = Config.Visual.CustomTime,
        Callback = function(v)
            Config.Visual.CustomTime = v
            UpdateWorldVisuals(true)
        end
    })

    WorldVisualsBox:AddSlider('TimeOfDaySlider', {
        Text = 'Time of Day (hr)', Default = Config.Visual.TimeOfDay,
        Min = 0, Max = 24, Rounding = 1, Compact = false,
        Callback = function(v)
            Config.Visual.TimeOfDay = v
            UpdateWorldVisuals(true)
        end
    })

    WorldVisualsBox:AddToggle('CustomAmbientTog', {
        Text = 'Custom Ambient Tint', Default = Config.Visual.CustomAmbient,
        Callback = function(v)
            Config.Visual.CustomAmbient = v
            UpdateWorldVisuals(true)
        end
    }):AddColorPicker('CustomAmbientCol', {
        Default = Config.Visual.AmbientColor, Title = 'Ambient Color',
        Callback = function(c)
            Config.Visual.AmbientColor = c
            UpdateWorldVisuals(true)
        end
    })
    end

    -- -------------------------------------------------------------------------
    -- TAB 3: GUN MODS (Gun Chams, Bullet Tracers & Rapid Fire Max 15%)
    -- -------------------------------------------------------------------------

    -- =========================================================================
    -- UI CALLBACKS: GUN MODS TAB
    -- =========================================================================
    do
    if Tabs.GunMods then
    local GunChamsBox = Tabs.GunMods:AddLeftGroupbox('Gun Chams')
    GunChamsBox:AddToggle('GunChams', {
        Text = 'Enable Gun Chams', Default = Config.GunMods.GunChams,
        Callback = function(v) Config.GunMods.GunChams = v end
    }):AddColorPicker('GunChamsCol', {
        Default = Config.GunMods.GunChamsColor, Title = 'Gun Chams Color',
        Callback = function(c) Config.GunMods.GunChamsColor = c end
    })

    GunChamsBox:AddSlider('GunChamsTrans', {
        Text = 'Chams Transparency', Default = 0.35,
        Min = 0.0, Max = 1.0, Rounding = 2, Compact = false,
        Callback = function(v) Config.GunMods.GunChamsTransparency = v end
    })

    local BulletBox = Tabs.GunMods:AddRightGroupbox('Bullet Tracers')
    BulletBox:AddToggle('BulletTracers', {
        Text = 'Enable Bullet Tracers', Default = Config.GunMods.BulletTracers,
        Callback = function(v) Config.GunMods.BulletTracers = v end
    }):AddColorPicker('TracerCol', {
        Default = Config.GunMods.BulletTracerColor, Title = 'Tracer Color',
        Callback = function(c) Config.GunMods.BulletTracerColor = c end
    })

    BulletBox:AddDropdown('TracerStyle', {
        Values = {'Classic', 'Laser', 'Beam', 'Lightning'},
        Default = 1, Multi = false, Text = 'Tracer Style',
        Callback = function(v) Config.GunMods.TracerStyle = v end
    })

    BulletBox:AddSlider('TracerDur', {
        Text = 'Tracer Fade Time (s)', Default = 0.9,
        Min = 0.2, Max = 3.0, Rounding = 1, Compact = false,
        Callback = function(v) Config.GunMods.TracerDuration = v end
    })

    BulletBox:AddLabel('• Weapon tools only; tracers fire from the muzzle on tool activation')

    local RapidBox = Tabs.GunMods:AddLeftGroupbox('Rapid Fire (Max 15%)')
    RapidBox:AddToggle('RapidFire', {
        Text = 'Enable Rapid Fire', Default = Config.GunMods.RapidFire,
        Callback = function(v) Config.GunMods.RapidFire = v end
    })

    -- Rapid Fire Max 15% as explicitly requested
    RapidBox:AddSlider('RapidBoost', {
        Text = 'Fire Rate Boost % (Max 15%)', Default = 10,
        Min = 1, Max = 15, Rounding = 0, Compact = false,
        Callback = function(v) Config.GunMods.RapidFireBoost = v end
    })
    RapidBox:AddLabel('• Accelerates weapon fire rate and auto-cycle by up to 15%')
    end
    end
    -- -------------------------------------------------------------------------
    -- TAB 4: PLAYER (FOV Changer & Arm Chams)
    -- -------------------------------------------------------------------------

    -- =========================================================================
    -- =========================================================================
    -- UI CALLBACKS: PLAYER FOV & ARM CHAMS TAB
    -- =========================================================================
    do
    if Tabs.Player then
    local FOVModBox = Tabs.Player:AddLeftGroupbox('Camera FOV')
    FOVModBox:AddToggle('FOVChanger', {
        Text = 'Enable Custom FOV', Default = Config.PlayerMods.FOVChanger,
        Callback = function(v)
            Config.PlayerMods.FOVChanger = v
            if not v and Camera then Camera.FieldOfView = DefaultCameraFOV end
        end
    })

    FOVModBox:AddSlider('FOVValue', {
        Text = 'Camera FOV (Max 120)', Default = 70,
        Min = 60, Max = 120, Rounding = 0, Compact = false,
        Callback = function(v)
            Config.PlayerMods.FOVValue = v
            if Config.PlayerMods.FOVChanger and Camera then Camera.FieldOfView = v end
        end
    })

    local ArmBox = Tabs.Player:AddRightGroupbox('Viewmodel Arm Chams')
    ArmBox:AddToggle('ArmChams', {
        Text = 'Enable Arm Chams', Default = Config.PlayerMods.ArmChams,
        Callback = function(v) Config.PlayerMods.ArmChams = v end
    }):AddColorPicker('ArmChamsCol', {
        Default = Config.PlayerMods.ArmChamsColor, Title = 'Arm Chams Color',
        Callback = function(c) Config.PlayerMods.ArmChamsColor = c end
    })

    ArmBox:AddSlider('ArmTrans', {
        Text = 'Arm Transparency', Default = 0.4,
        Min = 0.0, Max = 1.0, Rounding = 2, Compact = false,
        Callback = function(v) Config.PlayerMods.ArmChamsTransparency = v end
    })

    -- -------------------------------------------------------------------------
    -- Player Misc (Infinite Stamina)
    -- -------------------------------------------------------------------------
    local PlayerMiscBox = Tabs.Player:AddLeftGroupbox('Player Misc')
    PlayerMiscBox:AddToggle('InfiniteStamina', {
        Text = 'Infinite Stamina',
        Default = false,
        Tooltip = 'Keeps stamina/energy values topped up continuously',
    })

    -- -------------------------------------------------------------------------
    -- Freecam (Player tab)
    -- -------------------------------------------------------------------------
    local FreecamBox = Tabs.Player:AddRightGroupbox('Freecam')
    FreecamBox:AddToggle('EnableFreecam', {
        Text = 'Enable Freecam',
        Default = false,
        Tooltip = 'Detaches camera from character. W/A/S/D to move, E/Q for up/down.',
        Callback = function(val)
            Config.Freecam.Enabled = val
            ToggleFreecam(val)
        end
    }):AddKeyPicker('FreecamKey', {
        Default = 'C',
        SyncToggleState = true,
        Mode = 'Toggle',
        Text = 'Freecam Toggle',
        NoUI = false
    })

    FreecamBox:AddSlider('FreecamSpeed', {
        Text = 'Freecam Speed',
        Default = Config.Freecam.Speed,
        Min = 0.2,
        Max = 5,
        Rounding = 1,
        Compact = false,
        Callback = function(val) Config.Freecam.Speed = val end
    })
    end
    end

    FullScriptUnload = function()
        ScriptRunning = false
        Config.Combat.SilentAim.Enabled = false
        Config.Combat.Aimlock.Enabled = false
        Config.Combat.Wallbang = false
        Config.Combat.ShowFOV = false
        Config.Combat.Aimlock.ShowFOV = false
        Config.GunMods.GunChams = false
        Config.GunMods.BulletTracers = false
        Config.PlayerMods.FOVChanger = false
        Config.PlayerMods.ArmChams = false

        pcall(function() RunService:UnbindFromRenderStep("MelancholyAimlock") end)
        pcall(function() if FreecamActive then ToggleFreecam(false) end end)
        pcall(function() RestoreWorldVisuals() end)
        pcall(function() restoreNoRecoil() end)
        pcall(function() UninstallWallbangHook() end)
        pcall(function() UninstallSilentAimHook() end)
        pcall(function() CleanupESP() end)

        for _, d in ipairs({ FOVCircle, AimlockFOVCircle, FOVVisibleText, AimlockFOVVisibleText, SilentAimTracer, AimlockTracer }) do
            pcall(function() if d and d.Remove then d:Remove() end end)
        end

        for _, conn in ipairs(ScriptConnections) do
            pcall(function() conn:Disconnect() end)
        end
        table.clear(ScriptConnections)

        for _, inst in ipairs(CreatedInstances) do
            pcall(function() if inst and inst.Destroy then inst:Destroy() end end)
        end
        table.clear(CreatedInstances)

        pcall(function()
            if GuiDrawingBackend and GuiDrawingBackend.Container then
                GuiDrawingBackend.Container:Destroy()
                GuiDrawingBackend.Container = nil
            end
        end)
    end

    -- =========================================================================
    -- END OF COMBAT & ESP SOURCE REFERENCE
    -- =========================================================================
    end)()