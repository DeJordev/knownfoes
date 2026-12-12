-- History window. Created on first open, as a client window with the
-- client's scrolling list. Two panes share the window: the Known Enemies list,
-- and the detail of the one selected, with its Encounters and the mute and
-- delete controls in the footer. Escape closes it. It has no OnUpdate and,
-- while hidden, no events: it rebuilds what it shows each time it is shown and
-- after each change. While shown it listens only for entering combat, to close.

local addonName, ns = ...

local KnownEnemies = ns.Domain.KnownEnemies
local LevelGap = ns.Domain.Encounter.LevelGap
local Store = ns.Persistence.Store
local AddButton, AddHeader, AddText = ns.UI.AddButton, ns.UI.AddHeader, ns.UI.AddText
local ClassColor, SetItems = ns.UI.ClassColor, ns.UI.SetItems
local FullName = KnownEnemies.FullName

---Set at creation: `Core.lua` resolves the strings after this file loads.
---@type KnownFoesStrings
local L

local WIDTH, HEIGHT = 800, 520
local ICON_SIZE, LARGE_ICON_SIZE = 16, 24
-- Space between the inset's top and the list, for the column headers.
local HEADER_SPACE = 26
-- The Summary above the list pane's list: how many Known Enemies and deaths it
-- names, and the room the four cards take.
local SUMMARY_LIMIT, SUMMARY_HEIGHT = 3, 108

---@alias KnownFoesColumn { x: number, width: number }

-- Column layouts: left edge and width, relative to each pane's list. The class
-- icon sits left of the name.
local COLUMNS = {
  name = { x = 32, width = 200 },
  class = { x = 240, width = 170 },
  deaths = { x = 416, width = 76 },
  kills = { x = 498, width = 66 },
  last = { x = 570, width = 150 },
}
-- Place and Character get the most room: zone names and full names are long,
-- and a cut Character would lose its level. A cut cell shows in full in the
-- row's tooltip. The streak column holds only a short "×4". The outcome is
-- said in words, never by colour alone.
local ENCOUNTER_COLUMNS = {
  time = { x = 10, width = 100 },
  outcome = { x = 116, width = 70 },
  place = { x = 190, width = 154 },
  streak = { x = 348, width = 48 },
  character = { x = 400, width = 164 },
  gap = { x = 568, width = 54 },
  source = { x = 640, width = 94 },
}

---@param parent Frame
---@param column KnownFoesColumn
---@param style KnownFoesTextStyle
---@param justify "LEFT"|"RIGHT"?
---@return FontString
local function addCell(parent, column, style, justify)
  local text = AddText(parent, style, justify)
  text:SetPoint("LEFT", column.x, 0)
  text:SetWidth(column.width)
  return text
end

---@param time number Seconds since the epoch.
---@return string
local function formatDate(time)
  return date(L.DATE_FORMAT, math.floor(time)) --[[@as string]]
end

---@param encounter KnownFoesEncounter
---@return string
local function formatPlace(encounter)
  local zone, subzone = encounter.zone, encounter.subzone
  if zone and subzone then
    return L.PLACE_FORMAT:format(subzone, zone)
  end
  return subzone or zone or L.UNKNOWN_PLACE
end

---A list in the window's inset, below room for its column headers.
---@param parent Frame
---@param inset Frame
---@param initializer fun(row: Frame, item: any)
---@param elementType "Frame"|"Button"
---@param above number? Extra room above the column headers.
---@return KnownFoesScrollBox list
local function addList(parent, inset, initializer, elementType, above)
  local list = ns.UI.AddList(parent, initializer, elementType)
  list:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -HEADER_SPACE - (above or 0))
  list:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 4)
  return list
end

---@param pane Frame
---@param list Frame
---@param column KnownFoesColumn
---@param text string
---@param justify "LEFT"|"RIGHT"?
local function addHeader(pane, list, column, text, justify)
  AddHeader(pane, list, column.x, column.width, text, justify)
end

---Adds a subtle dark background and 1-unit border to a summary card.
---@param card Frame
local function styleCard(card)
  local bg = card:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.28)
  local function edge(point1, point2, width, height)
    local line = card:CreateTexture(nil, "BORDER")
    line:SetPoint(point1)
    line:SetPoint(point2)
    if width then
      line:SetWidth(width)
    end
    if height then
      line:SetHeight(height)
    end
    line:SetColorTexture(1, 1, 1, 0.08)
  end
  edge("TOPLEFT", "TOPRIGHT", nil, 1)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
  edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
  edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
end

---The Summary block at the top of the inset: four framed cards, each with a
---title, subtitle, divider and up to `SUMMARY_LIMIT` lines. Filled when the
---list pane is shown.
---@param pane Frame
---@param inset Frame
---@return Frame block Shown only while there is a history.
---@return fun(summary: KnownFoesSummary) fill
local function addSummary(pane, inset)
  local block = CreateFrame("Frame", nil, pane)
  block:SetPoint("TOPLEFT", inset, "TOPLEFT", 0, 0)
  block:SetPoint("TOPRIGHT", inset, "TOPRIGHT", 0, 0)
  block:SetHeight(SUMMARY_HEIGHT)

  local bottomDivider = block:CreateTexture(nil, "ARTWORK")
  bottomDivider:SetHeight(1)
  bottomDivider:SetPoint("BOTTOMLEFT", 8, 2)
  bottomDivider:SetPoint("BOTTOMRIGHT", -8, 2)
  ns.UI.SafeSetAtlas(bottomDivider, "Options_HorizontalDivider")

  ---@param x number
  ---@param width number
  ---@param title string
  ---@param subtitle string
  ---@return FontString[] lines
  local function addCard(x, width, title, subtitle)
    local card = CreateFrame("Frame", nil, block)
    card:SetPoint("TOPLEFT", x, -6)
    card:SetSize(width, SUMMARY_HEIGHT - 14)
    styleCard(card)

    local innerWidth = width - 16
    local head = AddText(card, "section")
    head:SetPoint("TOPLEFT", 8, -6)
    head:SetWidth(innerWidth)
    head:SetText(title)

    local sub = AddText(card, "dim")
    sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    sub:SetWidth(innerWidth)
    sub:SetText(subtitle)

    local divider = card:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -4)
    divider:SetPoint("RIGHT", card, "RIGHT", -8, 0)
    ns.UI.SafeSetAtlas(divider, "Options_HorizontalDivider")

    local lines, previous = {}, divider
    for i = 1, SUMMARY_LIMIT do
      local line = AddText(card, "data")
      line:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, i == 1 and -5 or -3)
      line:SetWidth(innerWidth)
      lines[i], previous = line, line
    end
    return lines
  end

  local overview = addCard(8, 184, L.SUMMARY_TITLE, L.SUMMARY_SUBTITLE)
  local top = addCard(198, 188, L.SUMMARY_TOP, L.SUMMARY_TOP_SUBTITLE)
  local recent = addCard(392, 218, L.SUMMARY_RECENT, L.SUMMARY_RECENT_SUBTITLE)
  local zones = addCard(616, 162, L.SUMMARY_ZONES, L.SUMMARY_ZONES_SUBTITLE)

  return block,
    function(summary)
      overview[1]:SetText(L.SUMMARY_TOTALS:format(summary.deaths, summary.kills))
      overview[2]:SetText(L.SUMMARY_KNOWN_ENEMIES:format(summary.knownEnemies))
      overview[3]:SetText(summary.nemesis and L.SUMMARY_NEMESIS:format(FullName(summary.nemesis)) or "")
      if summary.nemesis then
        overview[3]:SetTextColor(ClassColor(summary.nemesis.class))
      else
        overview[3]:SetTextColor(1, 1, 1)
      end
      for i = 1, SUMMARY_LIMIT do
        local knownEnemy, encounter, zone = summary.top[i], summary.recent[i], summary.zones[i]
        zones[i]:SetText(zone and L.SUMMARY_ZONE_LINE:format(zone.zone, zone.count) or "")
        top[i]:SetText(knownEnemy and L.SUMMARY_TOP_LINE:format(FullName(knownEnemy), knownEnemy.deaths) or "")
        if knownEnemy then
          top[i]:SetTextColor(ClassColor(knownEnemy.class))
        else
          top[i]:SetTextColor(1, 1, 1)
        end
        recent[i]:SetText(
          encounter and L.SUMMARY_RECENT_LINE:format(FullName(encounter.enemy), formatDate(encounter.time)) or ""
        )
        if encounter then
          recent[i]:SetTextColor(ClassColor(encounter.enemy.class))
        else
          recent[i]:SetTextColor(1, 1, 1)
        end
      end
    end
end

---Set at creation: where the Encounters are, for the row tooltip's streak.
---@type KnownFoesDB
local database

---@class KnownFoesHistoryRow: Button
---@field ClassIcon Texture
---@field Name FontString
---@field Class FontString
---@field Deaths FontString
---@field Kills FontString
---@field Last FontString
---@field knownEnemy KnownFoesKnownEnemy

---The row's tooltip: the full name, where the last Encounter was and the hint
---that a click opens the detail.
---@param row KnownFoesHistoryRow
local function showRowTooltip(row)
  local knownEnemy = row.knownEnemy
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(FullName(knownEnemy), ClassColor(knownEnemy.class))
  if knownEnemy.note then
    GameTooltip:AddLine(L.HISTORY_ROW_NOTE:format(knownEnemy.note), 1, 1, 1, true)
  end
  GameTooltip:AddLine(L.HISTORY_ROW_LAST_PLACE:format(formatPlace(knownEnemy.last)), 1, 1, 1, true)
  local streak =
    KnownEnemies.LongestStreak(KnownEnemies.Streaks(KnownEnemies.EncountersOf(database.encounters, knownEnemy.id)))
  if streak then
    local minutes = math.max(1, math.floor((streak.last - streak.first) / 60 + 0.5))
    GameTooltip:AddLine(L.HISTORY_ROW_STREAK:format(streak.count, minutes), 1, 1, 1)
  end
  GameTooltip:AddLine(L.HISTORY_ROW_HINT)
  GameTooltip:Show()
end

---@param row KnownFoesHistoryRow
---@param knownEnemy KnownFoesKnownEnemy
---@param onSelect fun(knownEnemy: KnownFoesKnownEnemy)
local function initRow(row, knownEnemy, onSelect)
  if not row.Name then
    row.ClassIcon = row:CreateTexture(nil, "ARTWORK")
    row.ClassIcon:SetSize(ICON_SIZE, ICON_SIZE)
    row.ClassIcon:SetPoint("LEFT", 10, 0)
    row.Name = addCell(row, COLUMNS.name, "name")
    row.Class = addCell(row, COLUMNS.class, "data")
    row.Deaths = addCell(row, COLUMNS.deaths, "data", "RIGHT")
    row.Kills = addCell(row, COLUMNS.kills, "data", "RIGHT")
    row.Last = addCell(row, COLUMNS.last, "data", "RIGHT")
    row:SetScript("OnClick", function(self)
      onSelect(self.knownEnemy)
    end)
    row:SetScript("OnEnter", showRowTooltip)
  end
  row.knownEnemy = knownEnemy
  row.Name:SetText(FullName(knownEnemy))
  row.Name:SetTextColor(ClassColor(knownEnemy.class))
  row.Class:SetText(ns.UI.SetClass(row.ClassIcon, knownEnemy.class))
  row.Deaths:SetText(tostring(knownEnemy.deaths))
  row.Kills:SetText(tostring(knownEnemy.kills))
  row.Last:SetText(formatDate(knownEnemy.lastTime))
end

---@class KnownFoesEncounterRow: Frame
---@field Time FontString
---@field Outcome FontString
---@field Place FontString
---@field Streak FontString
---@field Character FontString
---@field Gap FontString
---@field Source FontString

---@param gap integer?
---@return string
local function formatGap(gap)
  if not gap then
    return L.UNKNOWN_LEVEL
  elseif gap > 0 then
    return "+" .. gap
  end
  return tostring(gap)
end

---Provenance is shown as words, never by colour alone.
---@type table<KnownFoesProvenance, string>
local PROVENANCE_KEYS = { observed = "PROVENANCE_OBSERVED", inferred = "PROVENANCE_INFERRED", user = "PROVENANCE_USER" }

---A tooltip only when the client cut the place or the character: it shows both
---in full.
---@param row KnownFoesEncounterRow
local function showEncounterTooltip(row)
  if row.Place:IsTruncated() or row.Character:IsTruncated() then
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.Place:GetText(), 1, 1, 1, 1, true)
    GameTooltip:AddLine(row.Character:GetText(), 1, 1, 1)
    GameTooltip:Show()
  end
end

---@param row KnownFoesEncounterRow
---@param encounter KnownFoesEncounter
---@param streakOf table<KnownFoesEncounter, KnownFoesStreak> The streak each death belongs to.
local function initEncounterRow(row, encounter, streakOf)
  if not row.Time then
    row.Time = addCell(row, ENCOUNTER_COLUMNS.time, "data")
    row.Outcome = addCell(row, ENCOUNTER_COLUMNS.outcome, "data")
    row.Place = addCell(row, ENCOUNTER_COLUMNS.place, "data")
    row.Streak = addCell(row, ENCOUNTER_COLUMNS.streak, "data")
    row.Character = addCell(row, ENCOUNTER_COLUMNS.character, "data")
    row.Gap = addCell(row, ENCOUNTER_COLUMNS.gap, "data", "RIGHT")
    row.Source = addCell(row, ENCOUNTER_COLUMNS.source, "dim")
    -- A plain frame, unlike a button, gets OnEnter only once it takes the mouse.
    row:EnableMouse(true)
    row:SetScript("OnEnter", showEncounterTooltip)
  end
  row.Time:SetText(formatDate(encounter.time))
  row.Outcome:SetText(encounter.outcome == "kill" and L.OUTCOME_KILL or L.OUTCOME_DEATH)
  row.Place:SetText(formatPlace(encounter))
  local streak = streakOf[encounter]
  row.Streak:SetText(streak and ("×" .. streak.count) or "")
  local character = encounter.character
  row.Character:SetText(L.CHARACTER_FORMAT:format(FullName(character), character.level))
  local gap = LevelGap(encounter)
  row.Gap:SetText(formatGap(gap))
  row.Gap:SetTextColor(ns.UI.GapColor(gap))
  local provenance = encounter.provenance["enemy.id"]
  row.Source:SetText(L[PROVENANCE_KEYS[provenance] or "PROVENANCE_UNKNOWN"])
end

---@type Frame?
local window

---@param db KnownFoesDB
---@return Frame
local function create(db)
  L, database = ns.L, db
  local frame = ns.UI.AddWindow(addonName .. "HistoryWindow", L.HISTORY_TITLE, true)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  local inset = frame.Inset

  local listPane = CreateFrame("Frame", nil, frame)
  listPane:SetAllPoints()
  local detailPane = CreateFrame("Frame", nil, frame)
  detailPane:SetAllPoints()

  ---@type fun(knownEnemy: KnownFoesKnownEnemy)
  local showDetail

  -- List pane: search in the header, the list in the inset.

  ---@type fun()
  local refresh

  local search = ns.UI.AddSearchBox(listPane, 220, function()
    refresh()
  end)
  search:SetPoint("TOPLEFT", 74, -32)

  local summaryBlock, fillSummary = addSummary(listPane, inset)
  local list = addList(listPane, inset, function(row, knownEnemy)
    initRow(row --[[@as KnownFoesHistoryRow]], knownEnemy, showDetail)
  end, "Button", SUMMARY_HEIGHT)

  local message = AddText(listPane, "dim")
  message:SetPoint("TOPLEFT", list, "TOPLEFT", 8, -8)
  message:SetPoint("RIGHT", list, "RIGHT", -8, 0)
  message:SetWordWrap(true)

  ---@type KnownFoesKnownEnemy[]
  local all = {}
  ---@type KnownFoesKnownEnemySort
  local sortBy = "last"
  ---@type table<KnownFoesKnownEnemySort, Button>
  local sortButtons = {}

  refresh = function()
    local shown = KnownEnemies.Sort(KnownEnemies.Search(all, search:GetText()), sortBy)
    SetItems(list, shown)
    if #all == 0 then
      message:SetText(L.HISTORY_EMPTY)
    elseif #shown == 0 then
      message:SetText(L.HISTORY_NO_MATCH)
    else
      message:SetText("")
    end
    -- The active sort is the disabled button, which shows the arrow.
    for by, button in pairs(sortButtons) do
      button:SetEnabled(by ~= sortBy)
    end
  end

  local function showList()
    detailPane:Hide()
    all = KnownEnemies.FromEncounters(db.encounters)
    for _, knownEnemy in ipairs(all) do
      knownEnemy.note = Store.GetNote(db, knownEnemy.id)
    end
    summaryBlock:SetShown(#all > 0)
    fillSummary(KnownEnemies.Summary(db.encounters, SUMMARY_LIMIT))
    refresh()
    listPane:Show()
  end

  -- Column headers. Name, deaths and last time are also the sort buttons.
  ---@param by KnownFoesKnownEnemySort
  ---@param column KnownFoesColumn
  ---@param justify "LEFT"|"RIGHT"
  ---@param text string
  local function addSortButton(by, column, justify, text)
    local button = ns.UI.AddSortButton(listPane, text, column.width, justify, function()
      sortBy = by
      refresh()
    end)
    button:SetPoint("BOTTOMLEFT", list, "TOPLEFT", column.x, 2)
    sortButtons[by] = button
  end
  addSortButton("name", COLUMNS.name, "LEFT", L.COLUMN_NAME)
  addSortButton("deaths", COLUMNS.deaths, "RIGHT", L.COLUMN_DEATHS)
  addSortButton("last", COLUMNS.last, "RIGHT", L.COLUMN_LAST)
  addHeader(listPane, list, COLUMNS.class, L.COLUMN_CLASS)
  addHeader(listPane, list, COLUMNS.kills, L.COLUMN_KILLS, "RIGHT")

  -- Detail pane: Back and the Known Enemy in the header, the
  -- Encounters in the inset, the actions and the delete question in the footer.

  ---@type KnownFoesKnownEnemy?
  local selected

  local back = AddButton(detailPane, L.BACK, 90, showList)
  back:SetPoint("TOPLEFT", 70, -32)

  local classIcon = detailPane:CreateTexture(nil, "ARTWORK")
  classIcon:SetSize(LARGE_ICON_SIZE, LARGE_ICON_SIZE)
  classIcon:SetPoint("LEFT", back, "RIGHT", 16, -4)
  local nameText = AddText(detailPane, "large")
  nameText:SetPoint("TOPLEFT", classIcon, "TOPRIGHT", 8, 2)
  nameText:SetWidth(420)
  local classText = AddText(detailPane, "dim")
  classText:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -2)
  -- The Muted state is said in words and by the button's label, not by colour.
  local mutedText = AddText(detailPane, "head")
  mutedText:SetPoint("LEFT", classText, "RIGHT", 12, 0)

  local deleteButton, muteButton, noteLabel, noteBox
  local confirmText, confirmButton, cancelButton

  ---@param asking boolean
  local function showConfirm(asking)
    confirmText:SetShown(asking)
    confirmButton:SetShown(asking)
    cancelButton:SetShown(asking)
    deleteButton:SetShown(not asking)
    muteButton:SetShown(not asking)
    noteLabel:SetShown(not asking)
    noteBox:SetShown(not asking)
  end

  local function showMuted()
    if not selected then
      return
    end
    local muted = Store.IsMuted(db, selected.id)
    mutedText:SetText(muted and L.MUTED or "")
    muteButton:SetText(muted and L.UNMUTE or L.MUTE)
  end

  deleteButton = AddButton(detailPane, L.DELETE, 100, function()
    if not selected then
      return
    end
    confirmText:SetText(L.DELETE_CONFIRM:format(FullName(selected), selected.count))
    showConfirm(true)
  end)
  deleteButton:SetPoint("BOTTOMRIGHT", -6, 4)
  muteButton = AddButton(detailPane, L.MUTE, 100, function()
    if not selected then
      return
    end
    Store.SetMuted(db, selected.id, not Store.IsMuted(db, selected.id))
    showMuted()
  end)
  muteButton:SetPoint("RIGHT", deleteButton, "LEFT", -6, 0)

  -- The user's note, saved as it is typed. The client counts the limit in
  -- characters; the store cuts and cleans what it keeps.
  noteLabel = AddText(detailPane, "dim")
  noteLabel:SetPoint("BOTTOMLEFT", 12, 9)
  noteLabel:SetText(L.HISTORY_NOTE)
  noteBox = CreateFrame("EditBox", nil, detailPane, "InputBoxTemplate") --[[@as EditBox]]
  noteBox:SetHeight(20)
  noteBox:SetPoint("LEFT", noteLabel, "RIGHT", 10, 0)
  noteBox:SetPoint("RIGHT", muteButton, "LEFT", -12, 0)
  noteBox:SetAutoFocus(false)
  noteBox:SetMaxLetters(Store.NOTE_MAX)
  noteBox:SetScript("OnTextChanged", function(box, userInput)
    if userInput and selected then
      Store.SetNote(db, selected.id, box:GetText())
    end
  end)
  noteBox:SetScript("OnEscapePressed", noteBox.ClearFocus)
  noteBox:SetScript("OnEnterPressed", noteBox.ClearFocus)

  cancelButton = AddButton(detailPane, L.CANCEL, 100, function()
    showConfirm(false)
  end)
  cancelButton:SetPoint("BOTTOMRIGHT", -6, 4)
  confirmButton = AddButton(detailPane, L.DELETE_CONFIRM_BUTTON, 100, function()
    if not selected then
      return
    end
    Store.Delete(db, selected.id)
    showList()
  end, "danger")
  confirmButton:SetPoint("RIGHT", cancelButton, "LEFT", -6, 0)
  confirmText = AddText(detailPane, "data")
  confirmText:SetPoint("BOTTOMLEFT", 12, 9)
  confirmText:SetPoint("RIGHT", confirmButton, "LEFT", -12, 0)

  ---@type table<KnownFoesEncounter, KnownFoesStreak>
  local streakOf = {}
  local encounterList = addList(detailPane, inset, function(row, encounter)
    initEncounterRow(row --[[@as KnownFoesEncounterRow]], encounter, streakOf)
  end, "Frame")
  addHeader(detailPane, encounterList, ENCOUNTER_COLUMNS.time, L.COLUMN_DATE)
  addHeader(detailPane, encounterList, ENCOUNTER_COLUMNS.outcome, L.COLUMN_OUTCOME)
  addHeader(detailPane, encounterList, ENCOUNTER_COLUMNS.place, L.COLUMN_PLACE)
  addHeader(detailPane, encounterList, ENCOUNTER_COLUMNS.streak, L.COLUMN_STREAK)
  addHeader(detailPane, encounterList, ENCOUNTER_COLUMNS.character, L.COLUMN_CHARACTER)
  addHeader(detailPane, encounterList, ENCOUNTER_COLUMNS.gap, L.COLUMN_LEVEL_GAP, "RIGHT")
  addHeader(detailPane, encounterList, ENCOUNTER_COLUMNS.source, L.COLUMN_PROVENANCE)

  showDetail = function(knownEnemy)
    selected = knownEnemy
    listPane:Hide()
    nameText:SetText(FullName(knownEnemy))
    nameText:SetTextColor(ClassColor(knownEnemy.class))
    classText:SetText(ns.UI.SetClass(classIcon, knownEnemy.class))
    showMuted()
    noteBox:SetText(Store.GetNote(db, knownEnemy.id) or "")
    showConfirm(false)
    local encounters = KnownEnemies.EncountersOf(db.encounters, knownEnemy.id)
    streakOf = {}
    for _, streak in ipairs(KnownEnemies.Streaks(encounters)) do
      for _, encounter in ipairs(streak.encounters) do
        streakOf[encounter] = streak
      end
    end
    SetItems(encounterList, encounters)
    detailPane:Show()
  end

  -- The only event it listens for: entering combat closes the window.
  local function closeOnCombat()
    frame:Hide()
  end
  -- Each open starts on the list, which reflects any change made meanwhile.
  frame:SetScript("OnShow", function()
    ns.Platform.On("PLAYER_REGEN_DISABLED", closeOnCombat)
    showList()
  end)
  frame:SetScript("OnHide", function()
    ns.Platform.Off("PLAYER_REGEN_DISABLED", closeOnCombat)
    all = {}
    selected = nil
    streakOf = {}
    SetItems(list, {})
    SetItems(encounterList, {})
  end)
  return frame
end

ns.History = {}

---Closes the history window if it is open, so it never shows Known Enemies or
---mutes that another view has just changed.
function ns.History.Close()
  if window then
    window:Hide()
  end
end

---Opens the history window, creating it on first use, or closes it.
---It opens only out of combat, so it never distracts from a fight; in combat
---a local message says why. Entering combat closes it. Closing works at any
---time.
---@param db KnownFoesDB
function ns.History.Toggle(db)
  if window and window:IsShown() then
    window:Hide()
    return
  end
  if ns.Platform.InCombat() then
    print(ns.L.HISTORY_IN_COMBAT)
    return
  end
  if not window then
    window = create(db)
    window:Hide()
  end
  window:Show()
end
