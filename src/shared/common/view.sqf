// Shared TDM/GunGame client view (CMN_): loading screen, safe names in structured text, camera / view switching,
// night vision.

// ---- client screen ----

CMN_var_centerTextLayer = 1011;     // cut layer of the centered texts (loading, "press space")
CMN_var_fontNormal = "RobotoCondensed";         // GUI_FONT_NORMAL / GUI_FONT_BOLD of ui\ui.hpp, for structured text
CMN_var_fontBold = "RobotoCondensedBold";

// a screen text (ui\ui.sqf) in the middle of the screen, stays until CMN_fnc_hideCenterText. On a block (also the texts
// on a black screen, like the loading text); _boxed false only for a text that must stand alone
CMN_fnc_showCenterText = {
    params ["_text", ["_boxed", true]];

    [
        CMN_var_centerTextLayer,
        format ["<t align='center'>%1</t>", _text],
        [safeZoneX + safeZoneW / 2, safeZoneY + safeZoneH / 2, 0.5, 0.5],
        -1,
        -1,
        _boxed
    ] call UI_fnc_showTextBlocks;
};

CMN_fnc_hideCenterText = {
    [CMN_var_centerTextLayer] call UI_fnc_hideTextBlocks;
};

// a name (or any text) for structured text: & < > as entities, so it cannot break or inject markup
CMN_fnc_escapeText = {
    params ["_text"];

    ((toArray _text) apply {
        switch (_x) do {
            case 38: {"&amp;"};
            case 60: {"&lt;"};
            case 62: {"&gt;"};
            default {toString [_x]};
        }
    }) joinString ""
};

// scheduled: black screen with "Loading" as soon as the main display exists
// (no text while a vote dialog is open: common\vote.sqf)
CMN_fnc_showLoadingScreen = {
    waitUntil {!isNull (findDisplay 46)};
    cutText ["", "BLACK FADED", 999999, true];

    if (isNull (uiNamespace getVariable ["CMN_voteDialog", displayNull])) then {
        ["Loading, please wait..."] call CMN_fnc_showCenterText;
    };
};

/*
    Once at the client start. CMN_var_isLoading (public unit variable) is true while the game shows its own loading
    screen: from the start until the one of the mission start is gone, later while the client preloads the scene.
    Every loading display of the game (mission loading, the "not responding" and custom ones) registers itself as
    "RscDisplayLoading" in the uiNamespace (BIS_fnc_initDisplay); in multiplayer the client is also in the game (client
    state 10, "BRIEFING READ") with the main display. A preload that ends earlier does not end the first wait.
*/
CMN_fnc_trackLoading = {
    CMN_var_missionStartLoaded = false;
    player setVariable ["CMN_var_isLoading", true, true];

    onPreloadStarted {player setVariable ["CMN_var_isLoading", true, true];};
    onPreloadFinished {
        if CMN_var_missionStartLoaded then {
            player setVariable ["CMN_var_isLoading", false, true];
        };
    };

    [] spawn {
        waitUntil {
            sleep 0.1;
            !(isNull player) && {!(isNull (findDisplay 46))} &&
                {isNull (uiNamespace getVariable ["RscDisplayLoading", displayNull])} &&
                {!isMultiplayer || {getClientStateNumber >= 10}}
        };

        CMN_var_missionStartLoaded = true;
        player setVariable ["CMN_var_isLoading", false, true];
    };
};

// a human player (not a headless client) whose game is past its loading screen (CMN_fnc_trackLoading)
CMN_fnc_anyPlayerLoaded = {
    (allPlayers findIf {!(_x isKindOf "HeadlessClient_F") && {!(_x getVariable ["CMN_var_isLoading", true])}}) != -1
};

// true when all variables are defined on the namespace or object
CMN_fnc_varsDefined = {
    params ["_holder", "_varNames"];

    ((_varNames apply {_holder getVariable _x}) findIf {isNil "_x"}) == -1
};

/*
    Scheduled: shows _text and waits until space is pressed or _abortCondition is true.
    Returns true if space was pressed.
*/
CMN_fnc_waitForSpaceKey = {
    params ["_text", ["_abortCondition", {false}]];

    [_text] call CMN_fnc_showCenterText;
    CMN_var_spacePressed = false;

    private _ehId = (findDisplay 46) displayAddEventHandler ["KeyDown", {
        params ["", "_key"];

        if (_key == 57) then {
            CMN_var_spacePressed = true;
        };
    }];

    waitUntil {CMN_var_spacePressed || {call _abortCondition}};
    (findDisplay 46) displayRemoveEventHandler ["KeyDown", _ehId];
    call CMN_fnc_hideCenterText;

    CMN_var_spacePressed
};

CMN_fnc_enableGps = {
    player enableInfoPanelComponent ["right", "MinimapDisplay", true];
    player enableInfoPanelComponent ["left", "MinimapDisplay", false];
    openGPS true;
    player enableInfoPanelComponent ["left", "MinimapDisplay", true];
};

// ---- camera ----
// CMN_var_lastView remembers the last first/third person view while alive; restore it with "player switchCamera CMN_var_lastView".

// The thirdPerson param (CMN_PARAM_THIRD_PERSON) as CMN_var_thirdPersonMode: 0 never (also when the server's
// difficulty has no 3rd person view), 1 always, 2 only in a vehicle (a parachute and riding along attached to one
// included). The 3rd person view chosen last in a vehicle (CMN_var_vehicleView) is taken again on getting in.
CMN_var_thirdPersonMode = 1;
CMN_var_vehicleView = "EXTERNAL";

CMN_fnc_inVehicleView = {
    !(isNull objectParent player) || {!(isNull attachedTo player)}
};

CMN_fnc_thirdPersonAllowedNow = {
    switch (CMN_var_thirdPersonMode) do {
        case 0: {false};
        case 2: {call CMN_fnc_inVehicleView};
        default {true};
    }
};

// once in the client setup: the restriction of the param (view key blocked where not allowed, CMN_fnc_thirdPersonRuleLoop);
// returns the loop, scriptNull without a restriction
CMN_fnc_applyThirdPersonParam = {
    params ["_mode"];

    CMN_var_thirdPersonMode = [_mode, 0] select (difficultyOption "thirdPersonView" == 0);

    // no 3rd person by the difficulty: the engine keeps the player in the 1st person view itself
    if ((CMN_var_thirdPersonMode == 1) || {difficultyOption "thirdPersonView" == 0}) exitWith {scriptNull};

    (findDisplay 46) displayAddEventHandler ["KeyDown", {_this call CMN_fnc_keyDownThirdPerson}];
    [] spawn CMN_fnc_thirdPersonRuleLoop
};

// once in the client setup; _mode is the value of the thirdPerson param
CMN_fnc_initCameraView = {
    params ["_mode"];

    CMN_var_cameraViewLoopScript = scriptNull;
    [_mode] call CMN_fnc_applyThirdPersonParam;
    CMN_var_lastView = ["INTERNAL", "EXTERNAL"] select (CMN_var_thirdPersonMode == 1);
};

CMN_fnc_keyDownThirdPerson = {
    params ["", "_key"];

    if ((_key in actionKeys "personView") && {!(call CMN_fnc_thirdPersonAllowedNow)}) then {
        true
    }
};

// per frame while alive: back to the 1st person view where the 3rd person view is not allowed; in a vehicle (mode 2)
// the 3rd person view again on getting in if it was the last one used in a vehicle
CMN_fnc_thirdPersonRuleLoop = {
    private _inVehicle = false;

    waitUntil {
        if (alive player) then {
            private _nowInVehicle = (CMN_var_thirdPersonMode == 2) && {call CMN_fnc_inVehicleView};

            switch (true) do {
                case (_nowInVehicle && {!_inVehicle}): {
                    if ((CMN_var_vehicleView == "EXTERNAL") && {cameraView == "INTERNAL"}) then {
                        player switchCamera "EXTERNAL";
                    };
                };
                case _nowInVehicle: {
                    if (cameraView in ["EXTERNAL", "INTERNAL"]) then {
                        CMN_var_vehicleView = cameraView;
                    };
                };
                case (cameraView == "EXTERNAL"): {
                    player switchCamera "INTERNAL";
                };
            };

            _inVehicle = _nowInVehicle;
        } else {
            waitUntil {alive player};
            _inVehicle = false;
        };

        false
    };
};

CMN_fnc_cameraViewLoop = {
    waitUntil {
        if (CMN_var_lastView isNotEqualTo cameraView && {cameraView in ["EXTERNAL", "INTERNAL"]}) then {
            CMN_var_lastView = cameraView;
        };

        false
    };
};

// (re)starts the view tracking; only one instance runs at a time
CMN_fnc_startCameraViewLoop = {
    call CMN_fnc_stopCameraViewLoop;
    CMN_var_cameraViewLoopScript = [] spawn CMN_fnc_cameraViewLoop;
};

CMN_fnc_stopCameraViewLoop = {
    if (!isNil "CMN_var_cameraViewLoopScript" && {!isNull CMN_var_cameraViewLoopScript}) then {
        terminate CMN_var_cameraViewLoopScript;
    };
};

// ---- night vision ----
// CMN_var_nvGogglesEnabled is the player's wanted NV state; it survives respawns, loadout changes and spectating.

CMN_var_spectatorNvInterval = 0.2;  // how often the NV state is re-applied to the spectated unit

CMN_fnc_isNight = {
    dayTime < 4.5 || {dayTime > 19.5}
};

// once in the client setup
CMN_fnc_initNightVision = {
    CMN_var_nvGogglesEnabled = call CMN_fnc_isNight;
    CMN_var_isInVehicleVision = false;

    player addEventHandler ["VisionModeChanged", {_this call CMN_fnc_visionModeChanged}];
};

CMN_fnc_visionModeChanged = {
    params ["", "_visionMode"];

    if !(CMN_var_isInVehicleVision && {cameraView != "GUNNER"}) then {
        CMN_var_nvGogglesEnabled = _visionMode == 1;
    };

    CMN_var_isInVehicleVision = cameraView == "GUNNER";

    if (!CMN_var_isInVehicleVision) then {
        player action [["nvGogglesOff", "nvGoggles"] select CMN_var_nvGogglesEnabled, player];
    };
};

// turns the goggles back on after spawn, loadout or weapon changes
CMN_fnc_restoreNightVision = {
    if (CMN_var_nvGogglesEnabled) then {
        player action ["nvGoggles", player];
    };
};

// keeps NV toggling working inside the EG spectator (display 60492)
CMN_fnc_spectatorNightVisionLoop = {
    waitUntil {
        waitUntil {!isNull (findDisplay 60492)};

        (findDisplay 60492) displayAddEventHandler ["KeyDown", {
            params ["", "_key"];

            if (_key in actionKeys "nightVision" || {_key in actionKeys "TransportNightVision"}) then {
                CMN_var_nvGogglesEnabled = !CMN_var_nvGogglesEnabled;
                true
            };
        }];

        private _focus = objNull;
        private _nvState = !CMN_var_nvGogglesEnabled;
        private _nextApply = 0;

        waitUntil {
            camUseNVG CMN_var_nvGogglesEnabled;

            // the unit action is not free: on a focus or state change at once, otherwise a few times per second
            if (focusOn isNotEqualTo _focus || {CMN_var_nvGogglesEnabled isNotEqualTo _nvState} || {time >= _nextApply}) then {
                _focus = focusOn;
                _nvState = CMN_var_nvGogglesEnabled;
                _nextApply = time + CMN_var_spectatorNvInterval;
                _focus action [["nvGogglesOff", "nvGoggles"] select _nvState, _focus];
            };

            isNull (findDisplay 60492)
        };

        player action [["nvGogglesOff", "nvGoggles"] select CMN_var_nvGogglesEnabled, player];

        false
    };
};
