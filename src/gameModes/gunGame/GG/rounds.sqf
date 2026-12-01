// GunGame round end (server, clients react): the podium and the kill info, then the mission ends; the server starts it
// again for the next round (with the Map param Voting the players vote for its map at its start, GG\maps\maps.sqf).

GG_var_podiumDuration = 15;         // seconds of podium and kill info
GG_var_podiumLayer = 1013;          // cut layer of the podium (ui\ui.sqf screen text)

// time limit Auto: GG_var_timeLimitSafety times the expected duration of a round, the leader needs a kill every
// GG_var_timeLimitKillTime s plus this many per metre between two units (zone area / units); whole minutes in this range
GG_var_timeLimitKillTime = [6, 0.2];
GG_var_timeLimitSafety = 1.5;
GG_var_timeLimitRange = [5, 45];

// ---- server ----

// seconds of the time limit (timeLimit param, 0: none) for the round that starts now
GG_fnc_timeLimit = {
    private _setting = "timeLimit" call BIS_fnc_getParamValue;

    if (_setting == -1) exitWith {0};
    if (_setting > 0) exitWith {60 * _setting};

    private _stages = count GG_var_weaponList - 1;
    private _kills = (_stages - 1) * GG_var_killsPerStage + 1;
    private _units = 2 max (GG_var_wantedUnitAmount max count (allPlayers select {!(_x isKindOf "HeadlessClient_F")}));
    private _spacing = sqrt (GG_var_mapArea / _units);
    private _seconds = GG_var_timeLimitSafety * _kills * ((GG_var_timeLimitKillTime select 0) + (GG_var_timeLimitKillTime select 1) * _spacing);

    60 * ((GG_var_timeLimitRange select 0) max (ceil (_seconds / 60)) min (GG_var_timeLimitRange select 1))
};

// scheduled, at the start of the round: when the time is up, the leader (in team mode the leading team) wins
GG_fnc_runTimeLimit = {
    private _seconds = call GG_fnc_timeLimit;

    GG_var_roundEndTime = [0, serverTime + _seconds] select (_seconds > 0);
    publicVariable "GG_var_roundEndTime";

    if (_seconds <= 0) exitWith {};

    waitUntil {
        sleep 1;
        GG_var_ended || {serverTime >= GG_var_roundEndTime}
    };

    private _timeUp = false;

    // at once: a kill in the same frame must not end the round a second time
    isNil {
        if (!GG_var_ended) then {
            GG_var_ended = true;
            _timeUp = true;
        };
    };

    if (!_timeUp) exitWith {};

    if (!GG_var_teamMode) exitWith {
        private _leader = (call GG_fnc_rankedUnits) param [0, objNull];
        [[name _leader, "Nobody"] select (isNull _leader), [_leader]] spawn GG_fnc_endRound;
    };

    // the team further up the ladder, on the same stage the one with more kills on it
    GG_var_teamWeaponNums params ["_stage0", "_stage1"];
    GG_var_teamStageKills params ["_kills0", "_kills1"];

    private _teamIndex = switch (true) do {
        case (_stage0 != _stage1): {[0, 1] select (_stage1 > _stage0)};
        case (_kills0 != _kills1): {[0, 1] select (_kills1 > _kills0)};
        default {selectRandom [0, 1]};
    };
    private _side = GG_var_teamSides select _teamIndex;

    [GG_var_teamNames select _teamIndex, (call GG_fnc_activeUnits) select {([_x] call GG_fnc_teamOf) == _side}] spawn GG_fnc_endRound;
};

/*
    Scheduled: _winnerName (a unit's or a team's name) reached the end of the ladder with _winners (the unit, or the
    active members of the team). Kills no longer count (GG_var_ended), the AI is parked and the players are frozen
    behind the podium; then the mission ends.
*/
GG_fnc_endRound = {
    params ["_winnerName", "_winners"];

    GG_var_ended = true;
    GG_var_roundWon = true;
    publicVariable "GG_var_ended";
    call GG_fnc_refreshLeaderBoardServer;

    private _podium = call GG_fnc_podiumData;

    {
        [_x] call GG_fnc_suspendUnit;
    } forEach ((entities [["CAManBase"], [], true, true]) select {!isPlayer _x && {local _x} && {simulationEnabled _x}});

    [_winnerName, _podium] remoteExecCall ["GG_fnc_endRoundClient", [0, -2] select isDedicated];

    if (!isNil "KF_fnc_displayKillInfo") then {
        call KF_fnc_displayKillInfo;
    };

    sleep GG_var_podiumDuration;

    [_winners] remoteExecCall ["GG_fnc_endMissionLocal", 0];
};

// the best three of the round: [name, team (sideUnknown in free for all), stage, kills, deaths, best streak]
GG_fnc_podiumData = {
    ((call GG_fnc_rankedUnits) select [0, 3]) apply {
        [
            name _x,
            [_x] call GG_fnc_teamOf,
            _x getVariable ["GG_var_weaponNum", 0],
            _x getVariable ["GG_var_kills", 0],
            _x getVariable ["GG_var_deaths", 0],
            _x getVariable ["GG_var_bestStreak", 0]
        ]
    }
};

// every machine: ends the mission at once, without the signature closing shot; the winners get the victory debriefing
GG_fnc_endMissionLocal = {
    params ["_winners"];

    ["end1", (!hasInterface) || {player in _winners}, false] call BIS_fnc_endMission;
};

// ---- client ----

// the round is over: the player stops fighting and sees the podium on a dark screen
GG_fnc_endRoundClient = {
    params ["_winnerName", "_podium"];

    if (!hasInterface || {isNil "GG_var_playerSetUp"}) exitWith {};

    // at once, whenever the public variable arrives: closes an open respawn screen
    GG_var_ended = true;

    {
        if (!isNull _x) then {
            terminate _x;
        };
    } forEach [GG_var_spawnPlayerScript, GG_var_playZoneLoopScript];

    call CMN_fnc_stopCameraViewLoop;
    call CMN_fnc_hideCenterText;
    [player, false] call CMN_fnc_setSimulationGlobal;
    cutText ["", "BLACK OUT", 1, true];
    [_winnerName, _podium] call GG_fnc_showPodium;
};

GG_fnc_showPodium = {
    params ["_winnerName", "_podium"];

    private _accent = ["accent"] call UI_fnc_colorHtml;
    private _lines = [];

    {
        _x params ["_name", "_team", "_weaponNum", "_kills", "_deaths", "_bestStreak"];

        private _nameColor = [_accent, [_team] call UI_fnc_sideColorHtml] select (_team != sideUnknown);
        private _kd = if (_deaths == 0) then {_kills} else {[_kills / _deaths, 1] call BIS_fnc_cutDecimals};

        _lines pushBack format [
            "%1. <t color='%2'>%3</t>   %4/%5   %6 kills, %7 deaths, K/D %8, best streak %9",
            _forEachIndex + 1,
            _nameColor,
            [_name] call CMN_fnc_escapeText,
            _weaponNum,
            count GG_var_weaponList - 1,
            _kills,
            _deaths,
            _kd,
            _bestStreak
        ];
    } forEach _podium;

    private _text = format [
        "<t align='center' font='%1' size='1.4' color='%2'>%3 won the round</t><br/><br/><t align='center'>%4</t>",
        CMN_var_fontBold,
        _accent,
        [_winnerName] call CMN_fnc_escapeText,
        _lines joinString "<br/>"
    ];

    // a screen text (ui\ui.sqf) in the middle of the screen, without a block
    [
        GG_var_podiumLayer,
        _text,
        [safeZoneX + safeZoneW / 2, safeZoneY + 0.3 * safeZoneH, 0.5, 0],
        GG_var_podiumDuration,
        -1,
        false
    ] call UI_fnc_showTextBlocks;
};
