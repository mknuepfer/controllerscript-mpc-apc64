-----------------------------------------------------------------------------------------------
-- apc64.lua
--
-- Controls the MPC clip matrix with an Akai Professional APC64 (DAW port).
--   * 8x8 pads launch clips in the 8x8 window onto the clip matrix
--   * Play / Stop / Record drive the MPC transport
--   * Cursor buttons move the clip matrix window by 1; SHIFT + cursor moves it by 8
--   * Scene launch buttons 1-8 launch the scenes (rows) of the window
--
-- Note numbers and sysex come from Ableton's own APC64 remote script and third-party notes,
-- not from an Akai document. They have not been tested in MPC.
-----------------------------------------------------------------------------------------------

----------------------------------------- CONSTANTS -------------------------------------------

local deviceName = "apc64";            -- must match the file name; also used as the listener id
local dawPortIndex = 0;                -- Port ordering must match ordering in .ini file

local channel = 0;                     -- buttons and pads send on MIDI channel 1 (zero-based 0)

local ledChannel = 6;                  -- LED messages: channel 7 = full brightness
local padChannels = { 0, 6 };          -- Ableton's script addresses the pads on channel 7; try both

local firstPadNote = 0;                -- pads: notes 0-63, 0 = bottom left, 63 = top right
local numPads = 64;
local padColumns = 8;
local padRows = 8;

local playNote = 91;
local recordNote = 92;
local stopNote = 93;

-- Ableton's script: 94 up, 95 down, 96 left, 97 right (one third-party source swaps up/down).
local upNote = 94;
local downNote = 95;
local leftNote = 96;
local rightNote = 97;

local blinkLedChannel = 14;           -- LED channel 15 = blinking

local firstTrackSelectNote = 100;     -- track select 1-8: notes 100-107
local firstSceneNote = 112;            -- scene launch 1-8: notes 112-119
local numScenes = 8;

local shiftNote = 120;

local moveSmall = 1;
local moveBig = 8;

-- Sysex without F0 / F7. Header: manufacturer 47, device 00, product 53, then
-- command, length (2 x 7 bit), payload.
local colourWhiteFull = 3;             -- palette index: white
local colourWhiteDim = 2;              -- palette index: grey, shown on the half brightness channel
local dimLedChannel = 0;               -- LED channel 1 = half brightness

-- Clip states (api-reference.md, "Clip state values")
local stateNoSlot = 0;
local stateEmpty = 1;
local whiteStates = { [3] = true, [4] = true, [5] = true, [7] = true, [10] = true };

-- The APC64 LED palette: 128 RGB values, velocity = index.
local paletteHex = {
    0x000000, 0x1E1E1E, 0x7F7F7F, 0xFFFFFF, 0xFF4C4C, 0xFF0000, 0x590000, 0x190000,
    0xFFBD6C, 0xFF5400, 0x591D00, 0x271B00, 0xFFFF4C, 0xFFFF00, 0x595900, 0x191900,
    0x88FF4C, 0x54FF00, 0x1D5900, 0x142B00, 0x4CFF4C, 0x00FF00, 0x005900, 0x001900,
    0x4CFF5E, 0x00FF19, 0x00590D, 0x001902, 0x4CFF88, 0x00FF55, 0x00591D, 0x001F12,
    0x4CFFB7, 0x00FF99, 0x005935, 0x001912, 0x4CC3FF, 0x00A9FF, 0x004152, 0x001019,
    0x4C88FF, 0x0055FF, 0x001D59, 0x000819, 0x4C4CFF, 0x0000FF, 0x000059, 0x000019,
    0x874CFF, 0x5400FF, 0x190064, 0x0F0030, 0xFF4CFF, 0xFF00FF, 0x590059, 0x190019,
    0xFF4C87, 0xFF0054, 0x59001D, 0x220013, 0xFF1500, 0x993500, 0x795100, 0x436400,
    0x033900, 0x005735, 0x00547F, 0x0000FF, 0x00454F, 0x2500CC, 0x7F7F7F, 0x202020,
    0xFF0000, 0xBDFF2D, 0xAFED06, 0x64FF09, 0x108B00, 0x00FF87, 0x00A9FF, 0x002AFF,
    0x3F00FF, 0x7A00FF, 0xB21A7D, 0x402100, 0xFF4A00, 0x88E106, 0x72FF15, 0x00FF00,
    0x3BFF26, 0x59FF71, 0x38FFCC, 0x5B8AFF, 0x3151C6, 0x877FE9, 0xD31DFF, 0xFF005D,
    0xFF7F00, 0xB9B000, 0x90FF00, 0x835D07, 0x392B00, 0x144C10, 0x0D5038, 0x15152A,
    0x16205A, 0x693C1C, 0xA8000A, 0xDE513D, 0xD86A1C, 0xFFE126, 0x9EE12F, 0x67B50F,
    0x1E1E30, 0xDCFF6B, 0x80FFBD, 0x9A99FF, 0x8E66FF, 0x404040, 0x757575, 0xE0FFFF,
    0xA00000, 0x350000, 0x1AD000, 0x074200, 0xB9B000, 0x3F3100, 0xB35F00, 0x4B1502,
};

-- The 25 MPC channel colours (0xRRGGBB) and the closest of the 128 APC64 palette entries for each
-- (CIE Lab distance). Other colours fall back to
-- the nearest match in nearestPaletteIndex().
local mpcColours = {
    [0xFF0000] = 5,   -- Fire
    [0xFF6D17] = 96,   -- Orange
    [0xFF4400] = 84,  -- Tangerine
    [0xFF8800] = 108,-- Apricot
    [0xECEC24] = 12,  -- Yellow
    [0xFFD500] = 109, -- Canary
    [0xE6FF00] = 13,  -- Lemon
    [0xA2FF00] = 98,  -- Charteuse
    [0x55FF00] = 17,  -- Neon
    [0x11FF00] = 21,  -- Lime
    [0x00FF33] = 88,  -- Clover
    [0x00FF80] = 77,  -- Sea
    [0x00FFC4] = 90,  -- Mint
    [0x00F7FF] = 36,  -- Cyan
    [0x00AAFF] = 37,  -- Sky
    [0x0066FF] = 41,  -- Azure
    [0xA2A9AD] = 2,   -- Grey
    [0x0022FF] = 79,  -- Midnight
    [0x5200FF] = 49,  -- Indigo
    [0x6F00FF] = 81,  -- Violet
    [0xB200FF] = 94,  -- Grape
    [0xFF00FF] = 53,  -- Fuchsia
    [0xFF00BB] = 52,  -- Magenta
    [0xFF0077] = 56,  -- Coral
    [0x29B574] = 89,  -- Green
};

local displayWidth = 8;                -- characters per display line (as in Ableton's script)

local sysexDawModeOn = string.char(0x47, 0x00, 0x53, 0x1C, 0x00, 0x01, 0x01);
local sysexDawModeOff = string.char(0x47, 0x00, 0x53, 0x1C, 0x00, 0x01, 0x00);
local sysexSessionMode = string.char(0x47, 0x00, 0x53, 0x19, 0x00, 0x01, 0x00);

------------------------------------- SHARED VARIABLES ----------------------------------------

local shiftHeld = false;
local sessionMode = true;             -- false while the APC64 shows another pad mode (note, step...)
local colourCache = {};               -- 0xRRGGBB -> palette index

----------------------------------------- FUNCTIONS -------------------------------------------

local function resetState()
    shiftHeld = false;
    sessionMode = true;
    colourCache = {};
end

-- Nearest palette entry (RGB distance) for a colour that is not one of the 25 MPC colours.
local function nearestPaletteIndex(argb)
    local rgb = argb & 0xFFFFFF;
    local cached = colourCache[rgb];
    if cached ~= nil then
        return cached;
    end

    local exact = mpcColours[rgb];
    if exact ~= nil then
        colourCache[rgb] = exact;
        return exact;
    end

    local r = (rgb >> 16) & 0xFF;
    local g = (rgb >> 8) & 0xFF;
    local b = rgb & 0xFF;
    local best = colourWhiteFull;
    local bestDistance = nil;

    for index = 1, #paletteHex - 1 do
        local hex = paletteHex[index + 1];
        local pr = (hex >> 16) & 0xFF;
        local pg = (hex >> 8) & 0xFF;
        local pb = hex & 0xFF;
        local lowest = math.min(pr, pg, pb);
        local highest = math.max(pr, pg, pb);
        if highest >= 0x40 then
            local distance = (r - pr) * (r - pr) + (g - pg) * (g - pg) + (b - pb) * (b - pb);
            if bestDistance == nil or distance < bestDistance then
                bestDistance = distance;
                best = index;
            end
        end
    end

    colourCache[rgb] = best;
    return best;
end

local function padNote(column, row)
    return firstPadNote + (padRows - 1 - row) * padColumns + column;
end

local function setPadLight(column, row, colourIndex, channelForLed)
    apc64.midiOut.SendMIDINoteOn(channelForLed or ledChannel, padNote(column, row), colourIndex, dawPortIndex);
end

local function updatePad(column, row)
    local aperture = apc64.clipMatrixAperture;
    local globalColumn = aperture.ToGlobalColumn(column);
    if globalColumn >= mpc.tracks.normalTracks.Count.value then
        setPadLight(column, row, 0);
        return;
    end

    local state = aperture.clipProperties[column][row].State.value;
    if state == stateNoSlot then
        setPadLight(column, row, 0);
    elseif state == stateEmpty then
        setPadLight(column, row, colourWhiteDim, dimLedChannel);
    elseif whiteStates[state] then
        setPadLight(column, row, colourWhiteFull);
    else
        setPadLight(column, row, nearestPaletteIndex(aperture.trackProperties[column].Colour.value));
    end
end

local function updateTrackButton(column)
    local aperture = apc64.clipMatrixAperture;
    local note = firstTrackSelectNote + column;
    if aperture.ToGlobalColumn(column) >= mpc.tracks.normalTracks.Count.value then
        apc64.midiOut.SendMIDINoteOn(ledChannel, note, 0, dawPortIndex);
        return;
    end

    local colourIndex = nearestPaletteIndex(aperture.trackProperties[column].Colour.value);
    if aperture.trackProperties[column].Selected.value then
        apc64.midiOut.SendMIDINoteOn(ledChannel, note, colourIndex, dawPortIndex);
    else
        apc64.midiOut.SendMIDINoteOn(dimLedChannel, note, colourIndex, dawPortIndex);
    end
end

-- Single-colour buttons: on = velocity 1 on the brightness channel, off = velocity 0.
local function setButtonLight(note, ledChannelToUse)
    if ledChannelToUse == nil then
        apc64.midiOut.SendMIDINoteOn(0, note, 0, dawPortIndex);
    else
        apc64.midiOut.SendMIDINoteOn(ledChannelToUse, note, 1, dawPortIndex);
    end
end

local function updateTransportLights()
    local playing = mpc.sequencer.Playing.value;
    local recordState = mpc.sequencer.RecordState.value;

    setButtonLight(playNote, playing and ledChannel or nil);
    setButtonLight(stopNote, (not playing) and ledChannel or nil);

    if recordState == 2 then
        setButtonLight(recordNote, ledChannel);
    elseif recordState == 1 then
        setButtonLight(recordNote, blinkLedChannel);   -- record primed / pending
    else
        setButtonLight(recordNote, nil);
    end
end

-- Display line 0-2: sysex 47 00 53 10 <len> <line> <ascii...> 00
local function setDisplayLine(line, text)
    local ascii = {};
    for i = 1, math.min(#text, displayWidth) do
        local byte = string.byte(text, i);
        if byte < 0x20 or byte > 0x7E then
            byte = 0x20;
        end
        ascii[#ascii + 1] = string.char(byte);
    end
    local payload = string.char(line) .. table.concat(ascii) .. string.char(0);
    local sysex = string.char(0x47, 0x00, 0x53, 0x10, (#payload >> 7) & 0x7F, #payload & 0x7F) .. payload;
    apc64.midiOut.SendMIDISysex(sysex, dawPortIndex);
end

-- Name of the selected track, read from the window so that it always matches the lit track
-- button. Returns nil while no track in the window is selected (e.g. during a selection change).
local function selectedTrackName()
    local aperture = apc64.clipMatrixAperture;
    for column = 0, padColumns - 1 do
        if aperture.trackProperties[column].Selected.value then
            return tostring(aperture.trackProperties[column].Name.value);
        end
    end
    return nil;
end

local function updateDisplay(fallbackToCurrentTrack)
    local name = selectedTrackName();
    if name == nil and fallbackToCurrentTrack then
        name = tostring(mpc.tracks.currentTrack.Name.value);
    end

    setDisplayLine(0, "MPC");
    if name ~= nil then
        setDisplayLine(1, name);
    end
    setDisplayLine(2, string.format("%.1f BPM", mpc.project.BPM.value));
end

local function updateAllPads()
    for column = 0, padColumns - 1 do
        for row = 0, padRows - 1 do
            updatePad(column, row);
        end
        updateTrackButton(column);
    end
end

local function clearBindings()
    local aperture = apc64.clipMatrixAperture;
    mpc.tracks.Count:stopListening(deviceName);
    mpc.sequencer.Playing:stopListening(deviceName);
    mpc.project.BPM:stopListening(deviceName);
    mpc.sequencer.RecordState:stopListening(deviceName);
    for column = 0, padColumns - 1 do
        aperture.trackProperties[column].Colour:stopListening(deviceName);
        aperture.trackProperties[column].Selected:stopListening(deviceName);
        for row = 0, padRows - 1 do
            aperture.clipProperties[column][row].State:stopListening(deviceName);
        end
    end
end

local function refreshBindings()
    local aperture = apc64.clipMatrixAperture;
    clearBindings();

    mpc.tracks.Count:listen(function(count) updateAllPads() end, deviceName);
    mpc.project.BPM:listen(function(bpm) updateDisplay() end, deviceName);
    mpc.sequencer.Playing:listen(function(playing) updateTransportLights() end, deviceName);
    mpc.sequencer.RecordState:listen(function(state) updateTransportLights() end, deviceName);
    for column = 0, padColumns - 1 do
        aperture.trackProperties[column].Selected:listen(function(selected)
            updateTrackButton(column);
            updateDisplay();
        end, deviceName);
        aperture.trackProperties[column].Colour:listen(function(colour)
            updateTrackButton(column);
            for row = 0, padRows - 1 do
                updatePad(column, row);
            end
        end, deviceName);
        for row = 0, padRows - 1 do
            aperture.clipProperties[column][row].State:listen(function(state)
                updatePad(column, row);
            end, deviceName);
        end
    end

    updateAllPads();
    updateTransportLights();
    updateDisplay(true);
end

local function clearPadLights()
    setButtonLight(playNote, nil);
    setButtonLight(stopNote, nil);
    setButtonLight(recordNote, nil);
    for column = 0, padColumns - 1 do
        for row = 0, padRows - 1 do
            setPadLight(column, row, 0);
        end
        apc64.midiOut.SendMIDINoteOn(ledChannel, firstTrackSelectNote + column, 0, dawPortIndex);
    end
end

local function moveWindow(note)
    local step = moveSmall;
    if shiftHeld then
        step = moveBig;
    end

    local aperture = mpc.clipMatrixAperture;
    if note == upNote then
        aperture.MoveUp(step);
    elseif note == downNote then
        aperture.MoveDown(step);
    elseif note == leftNote then
        aperture.MoveLeft(step);
    elseif note == rightNote then
        aperture.MoveRight(step);
    end
end

local function handleRecord()
    if mpc.sequencer.RecordState.value ~= 0 then
        mpc.sequencer.RecordOff();
    else
        mpc.sequencer.Record();
    end
end

local function handlePad(index)
    -- Pad 0 is bottom left; window row 0 is the top row.
    local column = index % padColumns;
    local row = padRows - 1 - (index // padColumns);
    apc64.clipMatrixAperture.TriggerClip(column, row);
end

-- Redraw everything: the APC64 clears its LEDs when its pad mode changes.
local function refreshAllLights()
    updateAllPads();
    updateTransportLights();
    updateDisplay(true);
end

local function isCursorNote(note)
    return note == upNote or note == downNote or note == leftNote or note == rightNote;
end

local function addNote(noteChannel, note)
    apc64.mappings.script.AddNoteToScript(noteChannel, note);
end

local function removeNote(noteChannel, note)
    apc64.mappings.script.RemoveNoteToScript(noteChannel, note);
end

local function forEachMappedNote(action)
    for _, padChannel in ipairs(padChannels) do
        for pad = 0, numPads - 1 do
            action(padChannel, firstPadNote + pad);
        end
    end
    for track = 0, padColumns - 1 do
        action(channel, firstTrackSelectNote + track);
    end
    for scene = 0, numScenes - 1 do
        action(channel, firstSceneNote + scene);
    end
    action(channel, playNote);
    action(channel, recordNote);
    action(channel, stopNote);
    action(channel, upNote);
    action(channel, downNote);
    action(channel, leftNote);
    action(channel, rightNote);
    action(channel, shiftNote);
end

--------------------------- REQUIRED FUNCTIONS -------------------------
---------------------------- Called from MPC ---------------------------

function apc64.HandleMIDINoteOn(ch, note, velocity)
    if note >= firstPadNote and note < firstPadNote + numPads then
        if sessionMode then
            handlePad(note - firstPadNote);
        end
    elseif note >= firstTrackSelectNote and note < firstTrackSelectNote + padColumns then
        apc64.clipMatrixAperture.SelectTrack(note - firstTrackSelectNote);
    elseif note >= firstSceneNote and note < firstSceneNote + numScenes then
        apc64.clipMatrixAperture.TriggerRow(note - firstSceneNote);
    elseif note == shiftNote then
        shiftHeld = true;
    elseif note == playNote then
        mpc.sequencer.TogglePlay();
    elseif note == stopNote then
        mpc.sequencer.Stop();
    elseif note == recordNote then
        handleRecord();
    elseif isCursorNote(note) then
        moveWindow(note);
    end
end

function apc64.HandleMIDINoteOff(ch, note, velocity)
    if note == shiftNote then
        shiftHeld = false;
    end
end

function apc64.HandleMIDICC(ch, cc, value)
end

function apc64.HandleMIDISysex(sysexChars)
    -- Pad mode report: 47 00 53 19 <len> <len> <mode>; mode 0 = session, 1 = overview.
    if #sysexChars >= 5 and string.byte(sysexChars, 1) == 0x47 and string.byte(sysexChars, 4) == 0x19 then
        local mode = string.byte(sysexChars, #sysexChars);
        sessionMode = (mode == 0 or mode == 1);
        if sessionMode then
            refreshAllLights();
        end
    end
end

function apc64.HandleTimer()
end

function apc64.OnLoad()
    -- Script state survives disconnection and reconnection, so always start clean.
    resetState();

    apc64.midiOut.SendMIDISysex(sysexDawModeOn, dawPortIndex);
    apc64.midiOut.SendMIDISysex(sysexSessionMode, dawPortIndex);

    -- 8x8 window; it follows the window shown on the MPC's own screen.
    apc64.clipMatrixAperture.SetColumns(padColumns);
    apc64.clipMatrixAperture.SetRows(padRows);
    apc64.clipMatrixAperture.SetLabel("APC64");
    apc64.clipMatrixAperture.Show();

    forEachMappedNote(addNote);
    apc64.mappings.script.SetHandleSysex(true);

    refreshBindings();
end

function apc64.OnUnload()
    clearBindings();
    clearPadLights();
    forEachMappedNote(removeNote);
    apc64.mappings.script.SetHandleSysex(false);

    apc64.clipMatrixAperture.Hide();

    apc64.midiOut.SendMIDISysex(sysexDawModeOff, dawPortIndex);
end
