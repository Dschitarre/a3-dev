// Battle Royale death and spectator (client): dead is dead. A dead player watches his living team mates first (vanilla
// spectator camera with an own squad list, no free camera); once the whole team is out, everyone and the free camera.

BR_var_spectatorDelay = 3;              // seconds between death and the spectator
BR_var_spectatorFocusInterval = 0.5;

// "Killed" event handler
BR_fnc_killed = {
    if (BR_var_state!="warmup" && {!isNil "KF_fnc_markRoundEliminated"}) then {call KF_fnc_markRoundEliminated};
    setPlayerRespawnTime BR_var_noRespawnTime;
    call CMN_fnc_stopCameraViewLoop;

    [] spawn {
        sleep BR_var_spectatorDelay;

        // the kill cam (killfeed mod, its own start delay and length; Space skips it) runs first
        if (!isNil "KF_fnc_waitUntilKillCamDone") then {call KF_fnc_waitUntilKillCamDone};

        call BR_fnc_startSpectator;
    };
};

// "Respawn" event handler: only the warmup respawns (normally nobody dies there); later the new unit stays parked
BR_fnc_respawn = {
    params ["_unit"];

    if (BR_var_state == "warmup") exitWith {
        call BR_fnc_warmupSpawn;
    };

    [_unit] call BR_fnc_parkUnit;
    call BR_fnc_startSpectator;
};

BR_fnc_startSpectator = {
    call CMN_fnc_hideCenterText;
    cutText ["", "PLAIN", 0, true];

    // with the earplugs that are in (earplugs mod; the spectated unit's vehicle once the spectator is on it)
    1 fadeSound (call BR_fnc_earplugsVolume);

    private _teamAlive = ((call BR_fnc_myTeammates) findIf {alive _x && {_x != player}}) != -1;

    [!_teamAlive] call BR_fnc_openSpectator;

    if (_teamAlive) then {
        [] spawn BR_fnc_spectatorTeamLoop;
    };
};

BR_fnc_openSpectator = {
    params ["_freeCamera"];

    ["Terminate"] call BIS_fnc_EGSpectator;
    ["Initialize", [
        player,
        [independent],
        true,
        _freeCamera,
        _freeCamera,
        true,
        true,
        true,
        true,
        true
    ]] call BIS_fnc_EGSpectator;

    [] spawn BR_fnc_spectatorListLoop;
};

// ---- squad list (replaces the vanilla list, which goes by engine groups: AI and players of a squad are in different
// ones) ----

BR_var_spectatorDisplayIdd = 60492;     // RscDisplayEGSpectator
BR_var_spectatorListInterval = 1;
BR_var_spectatorGpsScale = 0.06;
BR_var_spectatorMapIdc = 62609;         // the spectator's map control
BR_var_downedCameraHeight = 5;          // m above a downed unit's pelvis, as the downed screen (AIS)
BR_var_downedCameraFov = 0.5;

// the top of the squad rows of the HUD (BR_fnc_hudLoop: the player and up to three mates, none without mates), the
// bottom of the screen without them
BR_fnc_hudTeamRowsTop = {
    private _mateCount = count (((missionNamespace getVariable ["BR_var_myTeammates", []]) - [player]) select [0, 3]);
    private _rows = [0, _mateCount + 1] select (_mateCount > 0);

    if (_rows == 0) exitWith {safeZoneY + safeZoneH};

    (call UI_fnc_gridCell) params ["", "_cellH"];

    safeZoneY + safeZoneH - _cellH * (BR_var_hudBottomOffset + (_rows - 1) * (BR_var_hudRowHeight + BR_var_hudRowGap))
};

/*
    Each frame while spectating: a downed (AIS) unit in focus is watched from right above, as the downed screen shows
    the own unit; the spectator's camera again for anything else.
*/
BR_fnc_downedSpectatorCamera = {
    private _focus = ["GetFocus"] call (uiNamespace getVariable ["RscDisplayEGSpectator_script", {objNull}]);
    private _downed = !isNull _focus && {alive _focus} && {_focus getVariable ["ais_unconscious", false]};

    if (!_downed) exitWith {
        if (!isNil "BR_var_downedCamera") then {
            BR_var_downedCamera cameraEffect ["terminate", "back"];
            camDestroy BR_var_downedCamera;
            BR_var_downedCamera = nil;
            (missionNamespace getVariable ["BIS_EGSpectatorCamera_camera", objNull]) cameraEffect ["internal", "back"];
        };
    };

    if (isNil "BR_var_downedCamera") then {
        BR_var_downedCamera = "camera" camCreate (getPosATL _focus);
        BR_var_downedCamera cameraEffect ["internal", "back"];
        BR_var_downedCamera camSetFOV BR_var_downedCameraFov;
    };

    private _pelvis = ASLToATL (_focus modelToWorldVisualWorld (_focus selectionPosition "pelvis"));

    BR_var_downedCamera camSetPos (_pelvis vectorAdd [0.01, 0.01, BR_var_downedCameraHeight]);
    BR_var_downedCamera camSetTarget _pelvis;
    BR_var_downedCamera camCommit 0;
};

// the living combatants by squad: [[squad name, [unit, ...]], ...]; while a team mate lives only the own squad
BR_fnc_spectatorSquads = {
    private _units = BR_var_rosterUnits select {alive _x && {_x != player}};
    private _ownTeam = player getVariable ["BR_var_teamId", -1];

    if ((_units findIf {(_x getVariable ["BR_var_teamId", -2]) == _ownTeam}) != -1) then {
        _units = _units select {(_x getVariable ["BR_var_teamId", -2]) == _ownTeam};
    };

    private _squads = createHashMap;

    {
        private _teamId = _x getVariable ["BR_var_teamId", -1];
        (_squads getOrDefaultCall [_teamId, {[]}, true]) pushBack _x;
    } forEach _units;

    private _teamIds = keys _squads;
    _teamIds sort true;

    _teamIds apply {
        [[format ["Squad %1", _x + 1], "Squad"] select (_x < 0), _squads get _x]
    }
};

/*
    Scheduled, while the spectator display is open: the vanilla unit list (a tree) is hidden and a tree of the squads
    takes its place, above the squad rows of the HUD; selecting a unit points the camera at it. Rebuilt when the squads
    change. Also a GPS, the camera over downed units, and none of the spectator's own unit drawing (3D icons, map):
    the mods draw the units.
*/
BR_fnc_spectatorListLoop = {
    disableSerialization;

    private _timeout = time + 10;
    waitUntil {!isNull (findDisplay BR_var_spectatorDisplayIdd) || {time > _timeout}};

    private _display = findDisplay BR_var_spectatorDisplayIdd;
    if (isNull _display) exitWith {};

    private _vanillaTrees = (allControls _display) select {ctrlType _x == 12};
    private _position = if (_vanillaTrees isEqualTo []) then {
        [safeZoneX + 0.01, safeZoneY + 0.1 * safeZoneH, 0.25, 0.6 * safeZoneH]
    } else {
        ctrlPosition (_vanillaTrees select 0)
    };

    private _tree = _display ctrlCreate ["UI_Tree", -1];
    _tree ctrlSetPosition _position;
    _tree ctrlCommit 0;
    _tree setVariable ["BR_var_units", createHashMap];

    _tree ctrlAddEventHandler ["TreeSelChanged", {
        params ["_tree", "_path"];

        private _unit = (_tree getVariable ["BR_var_units", createHashMap]) getOrDefault [str _path, objNull];

        if (!isNull _unit && {alive _unit}) then {
            ["SetFocus", [_unit]] call (uiNamespace getVariable ["RscDisplayEGSpectator_script", {}]);
        };
    }];

    // a GPS like the downed screen's, on the camera (the mapmarker mod draws everyone on it while spectating)
    [_display, {positionCameraToWorld [0, 0, 0]}, {BR_var_spectatorGpsScale}] call UI_fnc_createMinimap;

    private _downedCameraEh = addMissionEventHandler ["EachFrame", {call BR_fnc_downedSpectatorCamera}];
    private _shownSquads = [];

    waitUntil {
        if (isNull _display) exitWith {
            removeMissionEventHandler ["EachFrame", _downedCameraEh];

            if (!isNil "BR_var_downedCamera") then {
                camDestroy BR_var_downedCamera;
                BR_var_downedCamera = nil;
            };

            true
        };

        // the tree ends above the squad rows of the HUD
        _tree ctrlSetPositionH ((_position select 3) min (0 max ((call BR_fnc_hudTeamRowsTop) - (_position select 1) - 0.01)));
        _tree ctrlCommit 0;

        // the spectator map: the units of the mapmarker mod instead of the spectator's own (its Draw handlers go; the
        // mapmarker and BR's zone drawing add theirs again)
        private _map = _display displayCtrl BR_var_spectatorMapIdc;

        if (!isNull _map && {!(_map getVariable ["BR_var_ownDrawingRemoved", false])}) then {
            _map ctrlRemoveAllEventHandlers "Draw";
            _map setVariable ["BR_var_ownDrawingRemoved", true];
            _map setVariable ["BR_var_drawAdded", false];
            _map setVariable ["MM_var_drawEhId", -1];
        };

        // the units' 3D icons come from the tdicons mod: the spectator's own icon drawing (its Draw3D handler) goes
        removeMissionEventHandler ["Draw3D", missionNamespace getVariable ["BIS_EGSpectator_draw3D", -1]];
        missionNamespace setVariable ["BIS_EGSpectator_draw3D", -1];

        // the vanilla list (it shows itself again with the interface)
        {
            if (ctrlShown _x) then {_x ctrlShow false};
        } forEach _vanillaTrees;

        private _squads = call BR_fnc_spectatorSquads;

        if (_squads isNotEqualTo _shownSquads) then {
            _shownSquads = _squads;

            private _units = createHashMap;
            tvClear _tree;

            {
                _x params ["_squadName", "_members"];

                private _squadIndex = _tree tvAdd [[], _squadName];

                {
                    private _memberIndex = _tree tvAdd [[_squadIndex], _x getVariable ["BR_var_name", name _x]];
                    _units set [str [_squadIndex, _memberIndex], _x];
                } forEach _members;

                _tree tvExpand [_squadIndex];
            } forEach _squads;

            _tree setVariable ["BR_var_units", _units];
        };

        sleep BR_var_spectatorListInterval;
        false
    };
};

// scheduled: keeps the spectator on the team while a team mate lives, then opens it up
BR_fnc_spectatorTeamLoop = {
    waitUntil {
        sleep BR_var_spectatorFocusInterval;

        private _mates = (call BR_fnc_myTeammates) select {alive _x && {_x != player}};

        if (_mates isEqualTo [] || {BR_var_state == "ended"}) exitWith {true};

        // the spectator display's own focus functions (RscDisplayEGSpectator)
        private _displayFunction = uiNamespace getVariable ["RscDisplayEGSpectator_script", {objNull}];
        private _focus = ["GetFocus"] call _displayFunction;

        if (!(_focus in _mates)) then {
            ["SetFocus", [_mates select 0]] call _displayFunction;
        };

        false
    };

    [true] call BR_fnc_openSpectator;
};
