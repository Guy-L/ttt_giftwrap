--- @ignore
CLGAMEMODESUBMENU.base  = "base_gamemodesubmenu"
CLGAMEMODESUBMENU.title = "gift_opt_contents_title"
CLGAMEMODESUBMENU.icon = Material("vgui/ttt/menu/icon_box_hole")
CLGAMEMODESUBMENU.priority = 100
local utils = GW_Utils
local dbg   = GW_DBG
local TL    = LANG.TryTranslation

local curcont_bg = Color(90, 90, 95, 255)
local curcont_graytext = Color(150, 150, 150)
local curcont_pad = 20

local color_white = Color(255, 255, 255)
local color_yellow = Color(255, 255, 150)

local queuedSpawnIcons = {}
local lastRequestingImg = nil

local DISABLE_BUY_RANDOM = utils.Cvar("ttt2_giftwrap_disable_buy_random", "0", 0, 1, "Disables the button to buy a random gift for 1 credit.")

local function GenerateSpawnIcon(model)
    dbg.Log("Building spawn icon for "..model.."...")

    local wipSpawnIcon = vgui.Create("SpawnIcon", HELPSCRN._gwOptMenu)
    wipSpawnIcon:SetPos(-1000, -1000)
    wipSpawnIcon:SetModel(model)
    wipSpawnIcon:RebuildSpawnIcon()
    queuedSpawnIcons[model] = wipSpawnIcon
end

hook.Add("SpawniconGenerated", "TEST_GW_SPAWNICON", function(lastModel, imageName, modelsLeft)
    if queuedSpawnIcons[lastModel] then
        queuedSpawnIcons[lastModel]:Remove() -- TODO: broken, currently "fixed" by hiding wip icon off-screen (-1000, -1000)
        queuedSpawnIcons[lastModel] = nil

        -- if still available, set the image of the lastRequesting canvas to the generated image
        if IsValid(lastRequestingImg) then
            local imgPath = "spawnicons/" .. string.StripExtension(lastModel) .. ".png"

            if file.Exists("materials/" .. imgPath, "GAME") then
                lastRequestingImg:SetImage(imgPath)
            end
        end
    end
end)

local contentsRT = GetRenderTarget("gw_contents_icon_rt", 512, 512)
local contentsMat = CreateMaterial("gw_contents_icon_mat", "UnlitGeneric", {
    ["$basetexture"] = contentsRT:GetName(),
    ["$translucent"] = "1"
})

local function GenerateRenderIcon(ent, giftObj, giftData)
    dbg.Log("Manually rendering icon for " .. tostring(ent))

    -- camera offset so we see the whole box
    local center = ent:GetPos()
    --local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
    --local size = (maxs - mins):Length()
    local size = giftData:GetSize(giftObj) * 700 -- offsets the near-zero FOV

    local offset = ent:GetForward() + ent:GetRight() + ent:GetUp()
    local camPos = center + offset * size
    local camAng = (center - camPos):Angle()

    render.PushRenderTarget(contentsRT)
    render.Clear(0, 0, 0, 0, true, true)

    cam.Start3D(camPos, camAng, 1, 0, 0, 512, 512)
    render.SetLightingMode(1)
    ent:DrawModel()
    render.SetLightingMode(0)
    cam.End3D()

    render.PopRenderTarget()
    lastRequestingImg:SetMaterial(contentsMat)
end

local function SetModelImage(dImage, giftEnt, giftData)
    local wrappedEnt = giftEnt:GetStoredGift()
    local entModel

    if giftData and giftData.adjustments and type(giftData.adjustments.visual_override) == "table" then
        local override = giftData.adjustments.visual_override

        if override.type == "model" then
            entModel = override.path

        elseif override.type == "sprite" then
            dImage:SetImage(override.path)
            return
        end

    elseif IsValid(wrappedEnt) then
        entModel = wrappedEnt:GetModel()
        dbg.Log("Got preview image from live model:", entModel)

    elseif giftData then
        local giftImgPath, isMat = giftData:GetVisuals(giftEnt)

        if giftImgPath then
            dbg.Log("Got preview image from data:", giftImgPath)
            entModel = giftImgPath

            if isMat then
                dImage:SetImage(entModel)
                return
            end
        else
            dbg.Log("Failed to retrieve preview image from data")
        end
    end

    if not entModel then
        dImage:SetImage("vgui/ttt/vskin/icon_cross")
        return
    end

    local imgPath = "spawnicons/" .. string.StripExtension(entModel) .. ".png"

    if file.Exists("materials/"..imgPath, "GAME") then
        dImage:SetImage(imgPath)

    else
        dImage:SetImage("icon16/help.png")
        lastRequestingImg = dImage

        if giftData.category == GiftCategory.PhysBox then
            GenerateRenderIcon(wrappedEnt, giftEnt, giftData)
        else
            GenerateSpawnIcon(entModel)
        end
    end
end

function CreateStatusTable(parent, statusTable)
    parent:SetWide(175)
    local rowTall = 40

    for i, status in ipairs(statusTable) do
        local row = vgui.Create("DPanel", parent)
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, 6)
        row:SetTall(rowTall)
        row.Paint = nil

        -- LEFT: icon container
        local iconPanel = vgui.Create("DPanel", row)
        iconPanel:Dock(LEFT)
        iconPanel:SetWide(rowTall)
        iconPanel.Paint = nil

        local icon = vgui.Create("DImage", iconPanel)
        icon:SetImage(status.icon)
        icon:SetSize(24, 24)

        icon.PerformLayout = function(self)
            local pw, ph = self:GetParent():GetSize()
            self:SetPos((pw - self:GetWide()) / 2, (ph - self:GetTall()) / 2)
        end

        -- RIGHT: multiline text container
        local textPanel = vgui.Create("DPanel", row)
        textPanel:Dock(FILL)
        textPanel.Paint = nil

        local mainText
        local hasSubtext = status.subtext and status.subtext ~= ""

        if status.text then
            mainText = vgui.Create("DLabel", textPanel)
            mainText:SetText(utils.TL(status.text))
            mainText:SetWrap(true)
            mainText:SetFont("HudHintTextLarge")

            if status.highlightText then
                mainText:SetTextColor(color_yellow)
            end

        elseif status.lines then
            mainText = vgui.Create("DPanel", textPanel)
            local heightAcc = 0

            for _, line in ipairs(status.lines) do
                local fl = FancyLine(mainText, line.left, line.main, line.right, line.hlColor)
                heightAcc = heightAcc + fl:GetTall()
            end

            mainText:SetTall(heightAcc)
        end

        local subLabel
        local spacing = 1

        if hasSubtext then
            subLabel = vgui.Create("DLabel", textPanel)
            subLabel:SetText(utils.TL(status.subtext))
            subLabel:SetWrap(true)
            subLabel:SetFont("DermaDefault")
            subLabel:SetContentAlignment(4)
            subLabel:SetTextColor(curcont_graytext)
            subLabel:SizeToContentsY()
        end

        textPanel.PerformLayout = function(self, w, h)
            mainText:SetWide(w)
            mainText:SizeToContentsY()

            local totalH = mainText:GetTall()

            if subLabel then
                subLabel:SetWide(w)
                subLabel:SizeToContentsY()
                totalH = totalH + spacing + subLabel:GetTall()
            end

            local y = (h - totalH) * 0.5

            mainText:SetPos(0, y)

            if subLabel then
                subLabel:SetPos(0, y + mainText:GetTall() + spacing)
            end
        end
    end
end

function CreateCurrentContentsBox(giftEnt, giftData, parent)
    local curContents = vgui.Create("DPanel", parent)
    curContents:SetPaintBackground(true)
    curContents:SetBackgroundColor(curcont_bg)
    curContents.Paint = function(self, w, h)
        surface.SetDrawColor(curcont_bg)
        surface.DrawRect(0, 0, w, h)
    end
    curContents:Dock(TOP)
    curContents:DockMargin(curcont_pad, curcont_pad, curcont_pad, 0)
    curContents:SetTall(giftData and 175 or 100)

    -- HEADER
    local header = vgui.Create("DPanel", curContents)
    header:Dock(TOP)
    header:SetTall(30)

    header.Paint = function(self, w, h)
        surface.SetDrawColor(60, 60, 65, 255)
        surface.DrawRect(0, 0, w, h)
    end

    local headerLabel = vgui.Create("DLabel", header)
    headerLabel:Dock(LEFT)
    headerLabel:DockMargin(10, 0, 0, 0)

    headerLabel:SetFont("DermaDefaultBold")
    headerLabel:SetText(TL("gift_opt_current_content"))
    headerLabel:SizeToContents()
    headerLabel:SetContentAlignment(4)

    -- LEFT: image preview container
    local imgPanel = vgui.Create("DPanel", curContents)
    imgPanel:Dock(LEFT)
    imgPanel:DockMargin(10, 10, 10, 10)
    imgPanel.PerformLayout = function(self, w, h)
        local size = h * 0.7
        self:SetWide(size)
        self:SetTall(size)
    end
    imgPanel.Paint = nil

    local contentImg = vgui.Create("DImage", imgPanel)
    contentImg:Dock(FILL)
    SetModelImage(contentImg, giftEnt, giftData)
    contentImg:SetKeepAspect(true)

    -- RIGHT: status container
    local statusPanel = vgui.Create("DPanel", curContents)
    statusPanel:Dock(RIGHT)
    statusPanel:DockPadding(5, 10, 10, 10)
    statusPanel:SetWide(0)

    local statusTable = giftData and giftData:GetStatusTable(giftEnt) or {}
    if #statusTable > 0 then
        CreateStatusTable(statusPanel, statusTable)
    end

    -- MIDDLE: info text container
    local player = LocalPlayer()
    local textPanel = vgui.Create("DPanel", curContents)
    textPanel:Dock(FILL)
    textPanel:DockPadding(5, 10, 10, 10)
    textPanel.Paint = nil

    local name = vgui.Create("DLabel", textPanel)
    name:Dock(TOP)
    name:SetFont("DermaLarge")
    name:SetText(giftData and giftData:GetName(giftEnt, player) or "Nothing yet")
    name:SetTall(30)

    if giftData and giftData.placeholderEquip then
        local desc = vgui.Create("DLabel", textPanel)
        desc:Dock(TOP)
        desc:SetText("(auto-generated)\n" .. giftData:GetDesc(giftEnt, player))
        desc:SetWrap(true)
        desc:SetAutoStretchVertical(true)
        desc:SetTextColor(curcont_graytext)
        desc:SetTall(20)

    else
        local desc
        if giftData then
            local giftDesc = giftData:GetDesc(giftEnt, player, false, true)
            desc = FancyLine(textPanel, "It's ", giftDesc, giftData.autoGen and "! (auto-generated)" or "!")
        else
            desc = FancyLine(textPanel, "Go find something they'll ", "love", "!")
        end
        desc:SetTall(20)
        desc:DockMargin(0, 0, 0, 4)
        desc:SetWrap(true)

        if giftData then
            local sound = giftData:GetSound(giftEnt)
            AttributeLine(textPanel, "sounds", sound and sound.desc or nil, "It doesn't make a distinct sound")
            AttributeLine(textPanel, "smells", giftData:GetSmell(giftEnt), "It doesn't smell like anything")

            if giftEnt:GetIsContentsOnFire() then --will need to come up with a better system for attribute overrides..
                AttributeLine(textPanel, "feels",  GiftFeel.Hot, nil, color_yellow)
            else
                AttributeLine(textPanel, "feels",  giftData.attrib_feel, "Just holding it doesn't tell you much")
            end

            local sizeLine = FancyLine(textPanel, "Size: ", giftData:GetSizeStr(giftEnt), nil)
            sizeLine:SizeToContentsY()
            sizeLine:DockMargin(0, 0, 0, 2)
        end
    end

    -- BELOW: custom behavior info/warning
    for _, info in ipairs(utils.CollectInfo(giftData, giftEnt)) do
        local infoPanel = vgui.Create("DPanel", parent)
        infoPanel:SetPaintBackground(true)
        infoPanel.Paint = function(self, w, h)
            surface.SetDrawColor(60, 60, 65, 255)
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(curcont_bg)
            surface.DrawRect(0, 0, w, 1)
        end
        infoPanel:SetTall(35)
        infoPanel:DockMargin(curcont_pad, 0, curcont_pad, 0)
        infoPanel:Dock(TOP)

        -- warn/info icon
        local iconPanel = vgui.Create("DPanel", infoPanel)
        iconPanel:DockMargin(5, 1, 3, 0)
        iconPanel:Dock(LEFT)
        iconPanel:SetWide(35)
        iconPanel.Paint = nil
        --dbg.HighlightUI(iconPanel)

        local icon = vgui.Create("DImage", iconPanel)
        icon:SetImage(info.img)
        icon:SetSize(20, 20)

        icon.PerformLayout = function(self)
            local pw, ph = self:GetParent():GetSize()
            self:SetPos((pw - self:GetWide()) / 2, (ph - self:GetTall()) / 2)
        end

        -- message
        local textPanel = vgui.Create("DLabel", infoPanel)
        textPanel:Dock(FILL)
        textPanel:SetWrap(true)
        textPanel:SetFont("DermaDefaultBold")
        textPanel:SetText(info.msg)
        textPanel:SetTall(30)

        -- update
        if info.fn then
            infoPanel.Think = function(self)
                local newInfo = info.fn(giftEnt)

                icon:SetImage(newInfo.img)
                textPanel:SetText(newInfo.msg)
            end
        end
    end

    local spacer = vgui.Create("Panel", parent)
    spacer:SetTall(curcont_pad)
    spacer:Dock(TOP)
end

function FancyLine(parent, leftGrayText, mainText, rightGrayText, highlightColor, font)
    if not highlightColor then highlightColor = color_white end
    if not font then font = "DermaDefault" end
    local line = vgui.Create("DPanel", parent)
    line:Dock(TOP)

    local leftPart = vgui.Create("DLabel", line)
    leftPart:Dock(LEFT)
    leftPart:SetText(leftGrayText)
    leftPart:SetFont(font)
    leftPart:SetTextColor(curcont_graytext)
    leftPart:SizeToContents()

    if mainText then
        local whitePart = vgui.Create("DLabel", line)
        whitePart:Dock(LEFT)
        whitePart:SetText(mainText)
        whitePart:SetFont(font)
        whitePart:SetTextColor(highlightColor)
        whitePart:SizeToContents()
    end

    if rightGrayText then
        local rightPart = vgui.Create("DLabel", line)
        rightPart:Dock(LEFT)
        rightPart:SetText(rightGrayText)
        rightPart:SetFont(font)
        rightPart:SetTextColor(curcont_graytext)
        rightPart:SizeToContents()
    end

    line:SetTall(leftPart:GetTall())
    return line
end

function AttributeLine(parent, verb, value, placeholder, highlightColor)
    local attrLine

    if value then
        attrLine = FancyLine(parent, "→ It "..verb.." ", value, "...", highlightColor)
    else
        attrLine = FancyLine(parent, "→ "..placeholder.."...", highlightColor)
    end

    attrLine:SizeToContentsY()
    attrLine:DockMargin(0, 0, 0, 2)

    return attrLine
end

function CLGAMEMODESUBMENU:Populate(parent)
    local gwRef = HELPSCRN._gwRef
    local ply = LocalPlayer()

    if not IsValid(gwRef) then
        local error_line = vgui.Create("DLabel", parent)
        error_line:SetPos(40, 40)
        error_line:SetFont("DermaLarge")
        error_line:SetText(TL("gift_opt_error"))
        error_line:SizeToContents()
        return
    end

    -----------------------------------------------
    -- Current Contents ---------------------------
    local giftData = GetGiftDataFromLabel(gwRef:GetCachedDataLabel())
    CreateCurrentContentsBox(gwRef, giftData, parent)
    if not utils.IsLivingPlayer(ply) then return end

    ------------------------------------------------
    ---- Change Contents ---------------------------
    local wrapForm = vgui.CreateTTT2Form(parent, "gift_opt_change_content_form")
    local dropBtn = wrapForm:MakeButton({
        label = "gift_opt_change_form_drop_desc",
        buttonLabel = "gift_opt_change_form_drop",
        OnClick = function(slf)
            net.Start(GIFTWRAP_DROP_CONT_MSG)
            net.WriteEntity(gwRef)
            net.SendToServer()
        end
    })

    if not gwRef:HasGift() or not giftData or gwRef:GetIsOpening() then
        dropBtn:SetEnabled(false)
        dropBtn:SetTooltip(TL("gift_opt_change_form_drop_error_none"))

    elseif gwRef:GetPaperOnUndo() <= 0 then
        dropBtn:SetEnabled(false)
        dropBtn:SetTooltip(TL("gift_opt_change_form_drop_error_paper"))

    elseif not gwRef:OwnedByWrapper() or gwRef:GetIsRandomGift() then
        dropBtn:SetEnabled(false)
        dropBtn:SetTooltip(TL("gift_opt_change_form_drop_error_random"))
    end


    local randomBtn = wrapForm:MakeButton({
        label = "gift_opt_change_form_random_desc",
        buttonLabel = "gift_opt_change_form_random",
        OnClick = function(slf)
            net.Start(GIFTWRAP_RANDOM_GIFT_MSG)
            net.WriteEntity(gwRef)
            net.SendToServer()
        end
    })

    local shopBtn = wrapForm:MakeButton({
        label = "gift_opt_change_form_shop_desc",
        buttonLabel = "gift_opt_change_form_shop",
        OnClick = function(slf)
            if GetGlobalBool("ttt2_deathmatch_active", false) then
                RunConsoleCommand("dm_shop")
            else
                RunConsoleCommand("ttt_cl_traitorpopup")
            end
        end
    })

    if gwRef:HasGift() then
        randomBtn:SetEnabled(false)
        randomBtn:SetTooltip(TL("gift_opt_change_form_error_full"))
        shopBtn:SetEnabled(false)
        shopBtn:SetTooltip(TL("gift_opt_change_form_error_full"))

    elseif not GetGlobalBool("ttt2_deathmatch_active", false) then
        local rd = roles.GetByIndex(GetShopFallback(ply:GetSubRole()))
        local noShop = GetGlobalString("ttt_" .. rd.abbr .. "_shop_fallback") == SHOP_DISABLED
        local noCreds = ply:GetCredits() <= 0

        if DISABLE_BUY_RANDOM:GetBool() then
            randomBtn:SetEnabled(false)
            randomBtn:SetTooltip(TL("gift_opt_error_cvar"))
        elseif noCreds then
            randomBtn:SetEnabled(false)
            randomBtn:SetTooltip(TL("gift_opt_change_form_error_nocred"))
        end

        if noShop then
            shopBtn:SetEnabled(false)
            shopBtn:SetTooltip(TL("gift_opt_change_form_shop_error_role"))
        elseif noCreds then
            shopBtn:SetEnabled(false)
            shopBtn:SetTooltip(TL("gift_opt_change_form_error_nocred"))
        end
    end
end