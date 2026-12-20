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

local firstSceneNote = 112;            -- scene launch 1-8: notes 112-119
local numScenes = 8;

local shiftNote = 120;

local moveSmall = 1;
local moveBig = 8;

-- Sysex without F0 / F7. Header: manufacturer 47, device 00, product 53, then
-- command, length (2 x 7 bit), payload.
local sysexDawModeOn = string.char(0x47, 0x00, 0x53, 0x1C, 0x00, 0x01, 0x01);
local sysexDawModeOff = string.char(0x47, 0x00, 0x53, 0x1C, 0x00, 0x01, 0x00);
local sysexSessionMode = string.char(0x47, 0x00, 0x53, 0x19, 0x00, 0x01, 0x00);

------------------------------------- SHARED VARIABLES ----------------------------------------

local shiftHeld = false;

----------------------------------------- FUNCTIONS -------------------------------------------

local function resetState()
    shiftHeld = false;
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

local function isCursorNote(note)
    return note == upNote or note == downNote or note == leftNote or note == rightNote;
end

local function addNote(note)
    apc64.mappings.script.AddNoteToScript(channel, note);
end

local function removeNote(note)
    apc64.mappings.script.RemoveNoteToScript(channel, note);
end

local function forEachMappedNote(action)
    for pad = 0, numPads - 1 do
        action(firstPadNote + pad);
    end
    for scene = 0, numScenes - 1 do
        action(firstSceneNote + scene);
    end
    action(playNote);
    action(recordNote);
    action(stopNote);
    action(upNote);
    action(downNote);
    action(leftNote);
    action(rightNote);
    action(shiftNote);
end

--------------------------- REQUIRED FUNCTIONS -------------------------
---------------------------- Called from MPC ---------------------------

function apc64.HandleMIDINoteOn(ch, note, velocity)
    if note >= firstPadNote and note < firstPadNote + numPads then
        handlePad(note - firstPadNote);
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
end

function apc64.OnUnload()
    forEachMappedNote(removeNote);

    apc64.clipMatrixAperture.Hide();

    apc64.midiOut.SendMIDISysex(sysexDawModeOff, dawPortIndex);
end
