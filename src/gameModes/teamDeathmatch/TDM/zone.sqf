// Team Deathmatch play zone (server and client): shrinking zone and damage outside of it.

DM_fnc_resetPlayZone = {
    "DM_mrk_playZone" setMarkerSize DM_var_zoneStartSize;
    "DM_mrk_playZone" setMarkerPos DM_var_zoneStartPos;
};

// linear interpolation of the first two components (marker size and position)
DM_fnc_lerp2D = {
    params ["_from", "_to", "_ratio"];

    [
        (_from select 0) + ((_to select 0) - (_from select 0)) * _ratio,
        (_from select 1) + ((_to select 1) - (_from select 1)) * _ratio
    ]
};

/*
    The shrink plan of a round: [[position, size, duration], ...] from the start zone down to DM_var_zoneMinSize. Each
    step makes the zone DM_var_zoneShrinkKeep of its size around a random new centre that keeps it inside the old zone;
    it lasts as long as its edge needs at _edgeSpeed (the centre shift plus the shrink of the longer axis), so a unit on
    the edge can always follow it.
*/
DM_fnc_zoneShrinkPlan = {
    params ["_edgeSpeed"];

    private _dir = markerDir "DM_mrk_playZone";
    private _rect = markerShape "DM_mrk_playZone" == "RECTANGLE";
    private _pos = DM_var_zoneStartPos;
    private _size = DM_var_zoneStartSize;
    private _plan = [];

    while {(_size select 0) > DM_var_zoneMinSize || {(_size select 1) > DM_var_zoneMinSize}} do {
        private _newSize = _size apply {DM_var_zoneMinSize max (_x * DM_var_zoneShrinkKeep)};
        private _room = [(_size select 0) - (_newSize select 0), (_size select 1) - (_newSize select 1)];

        // a random offset within the room the smaller zone has inside the old one, in the zone's own axes
        private _offset = if (_rect) then {
            [(random 2 - 1) * (_room select 0), (random 2 - 1) * (_room select 1)]
        } else {
            private _r = sqrt random 1;
            private _angle = random 360;
            [_r * (sin _angle) * (_room select 0), _r * (cos _angle) * (_room select 1)]
        };
        _offset params ["_u", "_v"];

        // marker direction is clockwise from north: the zone's own axes into world axes
        private _newPos = [
            (_pos select 0) + _u * cos _dir + _v * sin _dir,
            (_pos select 1) - _u * sin _dir + _v * cos _dir
        ];
        private _edgeWay = (_pos distance2D _newPos) + selectMax _room;

        _plan pushBack [_newPos, _newSize, 1 max (_edgeWay / _edgeSpeed)];
        _pos = _newPos;
        _size = _newSize;
    };

    _plan
};

// shrinks the zone along its plan, the edge moving steadily; the server sees the marker every frame, clients a few
// times per second. At the smallest size it stays.
DM_fnc_zoneShrink = {
    // zoneShrinkSpeed: DM_var_zoneShrinkSpeed 1.3 Slow, 1 Normal, 0.7 Fast
    private _plan = [DM_var_zoneEdgeSpeed / DM_var_zoneShrinkSpeed] call DM_fnc_zoneShrinkPlan;
    private _totalDuration = 0;

    {
        _totalDuration = _totalDuration + (_x select 2);
    } forEach _plan;

    // with a round time limit the HUD timer shows that instead
    if (DM_var_roundTimeLimit == 0) then {
        DM_var_timerHdl = [ceil _totalDuration] spawn DM_fnc_timer;
    };

    private _lastPos = DM_var_zoneStartPos;
    private _lastSize = DM_var_zoneStartSize;

    {
        _x params ["_targetPos", "_targetSize", "_stepDuration"];

        private _startTime = time;
        private _nextBroadcast = 0;

        waitUntil {
            private _ratio = ((time - _startTime) / _stepDuration) min 1;
            private _size = [_lastSize, _targetSize, _ratio] call DM_fnc_lerp2D;
            private _pos = [_lastPos, _targetPos, _ratio] call DM_fnc_lerp2D;

            if (_ratio >= 1 || {time >= _nextBroadcast}) then {
                "DM_mrk_playZone" setMarkerSize _size;
                "DM_mrk_playZone" setMarkerPos _pos;
                _nextBroadcast = time + DM_var_zoneBroadcastInterval;
            } else {
                "DM_mrk_playZone" setMarkerSizeLocal _size;
                "DM_mrk_playZone" setMarkerPosLocal _pos;
            };

            _ratio >= 1
        };

        _lastPos = _targetPos;
        _lastSize = _targetSize;
    } forEach _plan;
};

// damages simulated units outside of the zone while a round is running (DM_var_zoneDamage once per second per unit)
DM_fnc_playZoneLoop = {
    waitUntil {
        if (DM_var_gameRunning) then {
            private _leavers = (entities [["CAManBase"], [], true, true]) select {
                simulationEnabled _x &&
                {!isPlayer _x || {!(_x getVariable ["CMN_var_isLoading", true])}} &&
                {!(getPosWorld _x inArea "DM_mrk_playZone")} &&
                {!(_x in DM_var_watchedUnits)}
            };

            {
                DM_var_watchedUnits pushBack _x;
                [_x] spawn DM_fnc_damageOutsideZone;
            } forEach _leavers;
        };

        sleep DM_var_playZonePollInterval;
        false
    };
};

DM_fnc_damageOutsideZone = {
    params ["_unit"];

    if (isPlayer _unit) then {
        ["outsidePlayzone"] remoteExecCall ["BIS_fnc_showNotification", _unit];
    };

    // stops at the round end and for parked units (pool AI, spectators), which wait outside of the zone
    while {alive _unit && {DM_var_gameRunning} && {simulationEnabled _unit}} do {
        if (getPosWorld _unit inArea "DM_mrk_playZone") exitWith {
            if (isPlayer _unit) then {
                ["backInPlayzone"] remoteExecCall ["BIS_fnc_showNotification", _unit];
            };

            sleep 1;
        };

        [_unit, damage _unit + DM_var_zoneDamage >= 1] call KF_fnc_tagZoneDamage;
        [_unit, DM_var_zoneDamage] call AH_fnc_changeDamage;
        sleep 1;
    };

    DM_var_watchedUnits deleteAt (DM_var_watchedUnits find _unit);
};
