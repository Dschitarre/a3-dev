// Battle Royale bombing zones (server; AI escape on the server): red circles inside the current zone that are shelled
// after a warning. Every phase from zone 2 on gets some, as long as the zone is large; the final phases stay free.
// Escape is always possible: a bombing zone lies inside the current circle, never on the next safe zone (the way
// inwards stays open) and never on another bombing zone, and its warning lasts long enough to run out of its middle.

BR_var_bombingMinZoneRadius = 700;      // no bombing in zones smaller than this (end game)
BR_var_bombingRadiusShare = 0.08;       // radius of a bombing zone: this share of the zone radius ...
BR_var_bombingRadiusRange = [80, 220];  // ... within this range (m)
BR_var_bombingZoneRadiusPerZone = 3500; // one more bombing zone per this many m of zone radius ...
BR_var_bombingMaxZones = 3;             // ... at most this many per phase
BR_var_bombingFootSpeed = 3;            // m/s assumed on foot over terrain: the warning lets a unit in the middle out ...
BR_var_bombingReactionTime = 10;        // ... plus this long to react
BR_var_bombingDurationBase = 25;        // s of shelling, plus radius / BR_var_bombingDurationPerMetre
BR_var_bombingDurationPerMetre = 8;
BR_var_bombingAreaPerShell = 25000;     // m2 per shell and second: shells per second (within BR_var_bombingShellRate)
BR_var_bombingShellRate = [0.6, 6];
BR_var_bombingShell = "Sh_82mm_AMOS";
BR_var_bombingShellHeight = 120;        // m above the ground the shells start at, falling at
BR_var_bombingShellSpeed = 150;         // m/s
BR_var_bombingStartDelay = [10, 40];    // s after the phase's zone is marked: the first warning, then staggered
BR_var_bombingSpacing = 100;            // m between the edges of two bombing zones
BR_var_bombingNextZoneGap = 60;         // m between a bombing zone and the next safe zone
BR_var_bombingMinLandShare = 0.6;       // share of land in a bombing zone (no zone over the sea)
BR_var_bombingTries = 60;               // random centers tried per bombing zone
BR_var_bombingEscapeMargin = 40;        // m beyond the edge an AI flees to
BR_var_bombingEscapeTurns = [0, 30, -30, 60, -60, 90, -90, 120, -120];
BR_var_bombingZones = [];               // [[center, radius, warnedAt, shellingFrom, shellingUntil, marker], ...]

// ---- server ----

// radius, warning time and duration of a bombing zone in a zone of _zoneRadius
BR_fnc_bombingSize = {
    params ["_zoneRadius"];

    BR_var_bombingRadiusRange params ["_minRadius", "_maxRadius"];
    private _radius = _minRadius max (_zoneRadius * BR_var_bombingRadiusShare) min _maxRadius;

    [_radius, BR_var_bombingReactionTime + _radius / BR_var_bombingFootSpeed, BR_var_bombingDurationBase + _radius / BR_var_bombingDurationPerMetre]
};

// a center for a bombing zone of _radius in the current circle, off the next one and the other bombing zones; places
// with combatants first. [] if none fits
BR_fnc_bombingCenter = {
    params ["_center", "_radius", "_nextCenter", "_nextRadius", "_bombRadius"];

    private _fits = [];

    for "_i" from 1 to BR_var_bombingTries do {
        private _pos = [_center, (_radius - _bombRadius) max 0] call BR_fnc_randomPosInCircle;

        if (
            !(surfaceIsWater _pos) &&
            {(_pos distance2D _nextCenter) > (_nextRadius + _bombRadius + BR_var_bombingNextZoneGap)} &&
            {(BR_var_bombingZones findIf {(_pos distance2D (_x select 0)) < ((_x select 1) + _bombRadius + BR_var_bombingSpacing)}) == -1} &&
            {([_pos, _bombRadius, 6] call BR_fnc_landShare) >= BR_var_bombingMinLandShare}
        ) then {
            _fits pushBack [{alive _x && {(_x distance2D _pos) < _bombRadius}} count BR_var_rosterUnits, _pos];
        };
    };

    if (_fits isEqualTo []) exitWith {[]};

    private _occupied = _fits select {(_x select 0) > 0};
    (selectRandom ([_fits, _occupied] select (_occupied isNotEqualTo []))) select 1
};

// scheduled, by BR_fnc_zoneLoop for each phase: the phase's bombing zones, one after the other
BR_fnc_bombingPhase = {
    params ["_phase", "_center", "_radius", "_nextCenter", "_nextRadius"];

    if (_phase < 2 || {_radius < BR_var_bombingMinZoneRadius}) exitWith {};

    // bombingZones param: BR_var_bombingFactor times as many (at least one)
    private _count = 1 max (floor (BR_var_bombingFactor * (floor (_radius / BR_var_bombingZoneRadiusPerZone) + 1))) min (1 max round (BR_var_bombingFactor * BR_var_bombingMaxZones));

    for "_i" from 1 to _count do {
        sleep ((BR_var_bombingStartDelay select 0) + random ((BR_var_bombingStartDelay select 1) - (BR_var_bombingStartDelay select 0)));

        if (BR_var_state == "ended" || {(BR_var_zone select 0) != _phase}) exitWith {};

        ([_radius] call BR_fnc_bombingSize) params ["_bombRadius", "_warning", "_duration"];
        private _bombCenter = [_center, _radius, _nextCenter, _nextRadius, _bombRadius] call BR_fnc_bombingCenter;

        if (_bombCenter isNotEqualTo []) then {
            [_bombCenter, _bombRadius, _warning, _duration] spawn BR_fnc_bombingRun;
        };
    };
};

// scheduled: marker and warning, the shelling, then the marker goes
BR_fnc_bombingRun = {
    params ["_center", "_radius", "_warning", "_duration"];

    private _marker = createMarker [format ["BR_mrk_bombing_%1", round serverTime], _center];
    _marker setMarkerShape "ELLIPSE";
    _marker setMarkerSize [_radius, _radius];
    _marker setMarkerBrush "FDiagonal";
    _marker setMarkerColor "ColorRed";

    private _start = serverTime + _warning;
    private _end = _start + _duration;
    private _zone = [_center, _radius, serverTime, _start, _end, _marker];
    BR_var_bombingZones pushBack _zone;

    ["brBombing", [format ["Bombing in %1 s: leave the red area", round _warning]]] call BR_fnc_notifyAll;
    diag_log format ["BR bombing warned: %1 m at %2, combatants inside %3", round _radius, _center apply {round _x},
        {alive _x && {(_x distance2D _center) < _radius}} count BR_var_rosterUnits];

    waitUntil {sleep 1; serverTime >= _start || {BR_var_state == "ended"}};

    private _inside = {alive _x && {(_x distance2D _center) < _radius}};
    private _atStart = BR_var_rosterUnits select _inside;
    diag_log format ["BR bombing: %1 m at %2, warning %3 s, %4 s, combatants inside at the start %5: %6", round _radius, _center apply {round _x},
        round _warning, round _duration, count _atStart, _atStart apply {[name _x, isPlayer _x, _x getVariable ["BR_var_aiState", ""],
        _x getVariable ["ais_unconscious", false], typeOf objectParent _x, round (_x distance2D _center)]}];

    BR_var_bombingShellRate params ["_minRate", "_maxRate"];
    private _rate = _minRate max ((pi * _radius ^ 2) / BR_var_bombingAreaPerShell) min _maxRate;

    while {serverTime < _end && {BR_var_state != "ended"}} do {
        private _pos = AGLToASL ([[_center, _radius] call BR_fnc_randomPosInCircle] call BR_fnc_groundPos);
        private _shell = createVehicle [BR_var_bombingShell, ASLToAGL (_pos vectorAdd [0, 0, BR_var_bombingShellHeight]), [], 0, "CAN_COLLIDE"];
        _shell setVectorDirAndUp [[0, 0, -1], [0, 1, 0]];
        _shell setVelocity [0, 0, -BR_var_bombingShellSpeed];

        sleep ((1 / _rate) * (0.5 + random 1));
    };

    diag_log format ["BR bombing over: of the %1 inside at the start %2 alive, %3 still inside", count _atStart,
        {alive _x} count _atStart, count (BR_var_rosterUnits select _inside)];
    deleteMarker _marker;
    BR_var_bombingZones deleteAt (BR_var_bombingZones find _zone);
};

// ---- AI (server) ----

// [center, radius] of the warned or running bombing zone at _pos (with the escape margin), [] if none
BR_fnc_bombingZoneAt = {
    params ["_pos"];

    private _index = BR_var_bombingZones findIf {(_pos distance2D (_x select 0)) < ((_x select 1) + BR_var_bombingEscapeMargin / 2)};

    if (_index == -1) exitWith {[]};
    (BR_var_bombingZones select _index) select [0, 2]
};

// a land spot BR_var_bombingEscapeMargin beyond the edge of the bombing zone: straight away from its middle (from the
// middle itself: towards the next zone), else turned aside
BR_fnc_bombingExit = {
    params ["_unit", "_zone"];

    _zone params ["_center", "_radius"];

    private _direction = if ((_unit distance2D _center) < 5) then {_center getDir (BR_var_zone select 4)} else {_center getDir _unit};
    private _exit = [];

    {
        private _pos = _center getPos [_radius + BR_var_bombingEscapeMargin, _direction + _x];

        if !(surfaceIsWater _pos) exitWith {
            _exit = _pos;
        };
    } forEach BR_var_bombingEscapeTurns;

    if (_exit isEqualTo []) then {
        _exit = _center getPos [_radius + BR_var_bombingEscapeMargin, _direction];
    };

    [_exit] call BR_fnc_groundPos
};

/*
    An AI in a warned or running bombing zone runs (or, as driver, drives) out of it before anything else; one outside
    whose way leads into one gets a new spot in the next zone instead (that never lies in a bombing zone). True if it
    acted.
*/
BR_fnc_aiBombingEscape = {
    params ["_unit"];

    if (BR_var_bombingZones isEqualTo []) exitWith {false};

    private _vehicle = objectParent _unit;

    if (!isNull _vehicle && {driver _vehicle != _unit}) exitWith {false};

    private _zone = [getPosATL _unit] call BR_fnc_bombingZoneAt;

    if (_zone isEqualTo []) exitWith {
        private _destination = _unit getVariable ["BR_var_aiDestination", []];

        if (_destination isEqualTo [] || {([_destination] call BR_fnc_bombingZoneAt) isEqualTo []}) exitWith {false};

        // no more looting in there: on to the zone
        _unit setVariable ["BR_var_aiState", "move"];
        [_unit] call BR_fnc_aiNewZoneSpot;
        [_unit, [_unit] call BR_fnc_aiZoneDestination, false] call BR_fnc_aiMoveTo;
        true
    };

    private _exit = [_unit, _zone] call BR_fnc_bombingExit;

    // running upright (travel mode), with the stuck watch
    if (isNull _vehicle) then {
        [_unit, _exit] call BR_fnc_aiMoveTo;
    } else {
        _unit doMove _exit;
    };

    true
};
