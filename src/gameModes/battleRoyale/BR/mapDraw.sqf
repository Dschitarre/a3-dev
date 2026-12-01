// the map controls of the open displays (main map, spectator, GPS, ...)
BR_fnc_getMapControls = {
    private _displays = [findDisplay 12, findDisplay 60492, findDisplay 314, findDisplay 46];
    _displays append (uiNamespace getVariable ["IGUI_displays", []]);
    private _maps = [];
    {
        {
            if (ctrlType _x in [100, 101]) then {
                _maps pushBackUnique _x;
            };
        } forEach allControls _x;
    } forEach (_displays select {!isNull _x});
    _maps
};

// Battle Royale map and 3D drawing (client): the zones, flight route and supply drops on every map (main map, GPS
// panel, spectator and splendid camera maps) and the zone edges in 3D. The units (the own squad, everyone while
// spectating) come from the mapmarker and tdicons mods (BR_fnc_startModsServer).
// Split from BR\hud.sqf (the on-screen HUD); colors from BR_fnc_initMapColors there.

BR_var_showDropMapIcons = true;
BR_var_showZone3D = true;
BR_var_mapMinZoomRadius = 400; // the map opens at least this wide around the next zone
BR_var_mapLineWidth = 4; // px: zone circles and the flight route on the maps ...
BR_var_mapSegmentPixels = 12; // ... a circle drawn as pieces about this many pixels long ...
BR_var_mapSegmentRange = [24, 160]; // ... at least / at most this many
BR_var_mapSegmentOverlap = 1.02; // pieces a bit longer than their share: no gaps at the joints
BR_var_mapDrawCheckInterval = 1; // s: maps that showed up get the zone drawing
BR_var_gpsPanelInterval = 0.25; // s: the GPS is kept in (during the flight: open in) the right info panel this often
BR_var_zoneEdgeDrawDistance = 600; // the zone edges are drawn this far around the camera ...
BR_var_zoneEdgeStep = 15; // ... in pieces this long ...
BR_var_zoneEdgeHeights = [0.5, 10, 20, 30, 40, 50]; // ... as lines at these heights above the ground: a wall
                                                     // that rises over the trees
BR_var_iconAircraft = "\A3\ui_f\data\map\vehicleicons\iconPlane_ca.paa";
BR_var_iconJumpEnd = "\A3\ui_f\data\map\markers\military\end_CA.paa";
BR_var_iconCrate = "\A3\ui_f\data\map\markers\military\box_CA.paa";

// ---- GPS panel ----
// The GPS shows in the right info panel: open and not closable during the flight, afterwards the GPS key switches it
// off and on there. The left panel's minimap component is switched off (the GPS key then opens the right one); a
// minimap that still shows up on the left (a vehicle's own panels) moves to the right.

// whether the info panel ("left" / "right") shows the minimap (infoPanel: [component class, component type])
BR_fnc_isGpsPanel = {
    params ["_panel"];

    ((str (infoPanel _panel)) find "Minimap") >= 0
};

// opens the GPS in the right panel (by the component's class, else by its type); where that panel has no minimap
// (some vehicle seats) it opens wherever the engine puts it
BR_fnc_showGpsRight = {
    if (["right"] call BR_fnc_isGpsPanel) exitWith {};

    setInfoPanel ["right", "MinimapDisplay"];

    if !(["right"] call BR_fnc_isGpsPanel) then {
        setInfoPanel ["right", "MinimapDisplayComponent"];
    };

    if (!visibleGPS) then {
        openGPS true;
    };
};

// scheduled, the whole session
BR_fnc_gpsPanelLoop = {
    while {true} do {

        // each unit the player controls once (a takeover brings a new one)
        if !(player getVariable ["BR_var_gpsLeftOff", false]) then {
            player setVariable ["BR_var_gpsLeftOff", true];
            player enableInfoPanelComponent ["left", "MinimapDisplay", false];
        };

        // not while the map is open: nothing may close it
        if (!visibleMap) then {
            if (["left"] call BR_fnc_isGpsPanel) then {
                call BR_fnc_showGpsRight;

                if (["right"] call BR_fnc_isGpsPanel) then {
                    setInfoPanel ["left", "EmptyDisplay"];
                };
            };

            if (player getVariable ["BR_var_aboard", false] && {!(["right"] call BR_fnc_isGpsPanel)}) then {
                call BR_fnc_showGpsRight;
            };
        };

        sleep BR_var_gpsPanelInterval;
    };
};

// ---- map ----

// the main map opens where it was closed last (as in SC), the first time on the next safe zone (BR_fnc_mapZoom)
BR_var_mapView = []; // [scale, center] when the map was closed last

// "Map" mission event handler
BR_fnc_mapView = {
    params ["_isOpened"];

    private _map = (findDisplay 12) displayCtrl 51;

    if (_isOpened) exitWith {
        if (BR_var_mapView isEqualTo []) exitWith {call BR_fnc_mapZoom};

        _map ctrlMapAnimAdd [0, BR_var_mapView select 0, BR_var_mapView select 1];
        ctrlMapAnimCommit _map;
    };

    if (!isNull _map) then {
        BR_var_mapView = [ctrlMapScale _map, _map ctrlMapScreenToWorld [0.5, 0.53]];
    };
};

// the main map on the next safe zone
BR_fnc_mapZoom = {
    BR_var_zone params ["", "", "", "", "_nextCenter", "_nextRadius"];

    // before the first shrink on the current zone (the next one is not shown yet)
    if !(call BR_fnc_nextZoneShown) then {
        ([] call BR_fnc_zoneCurrent) params ["_center", "_radius"];
        _nextCenter = _center;
        _nextRadius = _radius;
    };

    mapAnimAdd [0, (call CMN_fnc_mapScaleFactor) * 2 * (_nextRadius max BR_var_mapMinZoomRadius) * 1e-4, _nextCenter];
    mapAnimCommit;
};

/*
    Scheduled: the zones, flight route, team and crates on every map that shows up - the main map, the GPS panel, the
    spectator's map (RscDisplayEGSpectator) and the splendid camera's map (RscDisplayCamera); each map once.
*/
BR_fnc_mapDrawLoop = {
    disableSerialization;

    while {true} do {
        {
            if (!isNull _x && {!(_x getVariable ["BR_var_drawAdded", false])}) then {
                _x setVariable ["BR_var_drawAdded", true];
                _x ctrlAddEventHandler ["Draw", {_this call BR_fnc_drawMap}];
            };
        } forEach (call BR_fnc_getMapControls);

        sleep BR_var_mapDrawCheckInterval;
    };
};

// map "Draw" event handler: current circle (danger color), next safe zone (white), flight route, aircraft and crates
// (accent)
BR_fnc_drawMap = {
    params ["_map"];

    BR_var_zone params ["_phase", "", "", "", "_nextCenter", "_nextRadius"];

    ([] call BR_fnc_zoneCurrent) params ["_center", "_radius"];

    private _metresPerPixel = [_map] call BR_fnc_mapMetresPerPixel;

    // both circles from the first shrink on: before it, the zone is the whole map
    if (call BR_fnc_nextZoneShown) then {
        [_map, _center, _radius, BR_var_colorDanger, _metresPerPixel] call BR_fnc_drawThickCircle;
    };

    if (call BR_fnc_nextZoneShown) then {
        [_map, _nextCenter, _nextRadius, [1, 1, 1, 1], _metresPerPixel] call BR_fnc_drawThickCircle;
    };

    if (BR_var_state == "flight" && {!isNil "BR_var_flightRoute"}) then {
        [_map] call BR_fnc_drawFlight;
    };

    {
        if (!isNull _x) then {
            _map drawIcon [BR_var_iconCrate, BR_var_colorAccent, getPosASL _x, 22, 22, 0, "Supply drop", 1, 0.04, "RobotoCondensed", "right"];
        };
    } forEach ([[], BR_var_airdropCrates] select BR_var_showDropMapIcons);
};

// metres of the map per screen pixel (the thick lines keep their width in pixels at every zoom)
BR_fnc_mapMetresPerPixel = {
    params ["_map"];

    (_map ctrlMapScreenToWorld [0.5, 0.5]) distance2D (_map ctrlMapScreenToWorld [0.5 + pixelW, 0.5])
};

// the fill of a solid color (opaque: overlapping pieces show no seams)
BR_fnc_mapFill = {
    params ["_color"];

    format ["#(rgb,8,8,3)color(%1,%2,%3,1)", _color select 0, _color select 1, _color select 2]
};

// a straight piece of a thick line: a filled rectangle from _from to _to, _width metres wide, a bit longer (no gaps)
BR_fnc_drawThickSegment = {
    params ["_map", "_from", "_to", "_color", "_fill", "_width"];

    private _length = _from distance2D _to;

    if (_length <= 0) exitWith {};

    _map drawRectangle [
    (_from vectorAdd _to) vectorMultiply 0.5,
    _width / 2,
    _length / 2 * BR_var_mapSegmentOverlap + _width / 2,
    _from getDir _to,
    _color,
    _fill
    ];
};

/*
    A circle BR_var_mapLineWidth pixels wide: filled rectangles along it (offset ellipses and lines aliased into a
    dashed pattern), as many as its length on the screen needs (BR_var_mapSegmentPixels each).
*/
BR_fnc_drawThickCircle = {
    params ["_map", "_center", "_radius", "_color", "_metresPerPixel"];

    if (_radius <= 0) exitWith {};

    private _opaque = (_color select [0, 3]) + [1];
    private _fill = [_opaque] call BR_fnc_mapFill;
    private _width = BR_var_mapLineWidth * _metresPerPixel;
    BR_var_mapSegmentRange params ["_minCount", "_maxCount"];

    // (max / min bind tighter than select: "range select 0 max x" was "range select (0 max x)", out of range - no circle)
    private _count = (_minCount max (round (2 * pi * _radius / (_metresPerPixel max 0.001) / BR_var_mapSegmentPixels))) min _maxCount;
    private _step = 360 / _count;
    private _previous = _center getPos [_radius, 0];

    for "_i" from 1 to _count do {
        private _next = _center getPos [_radius, _i * _step];

        [_map, _previous, _next, _opaque, _fill, _width] call BR_fnc_drawThickSegment;
        _previous = _next;
    };
};

// a line BR_var_mapLineWidth pixels wide: one filled rectangle
BR_fnc_drawThickLine = {
    params ["_map", "_from", "_to", "_color", "_metresPerPixel"];

    private _opaque = (_color select [0, 3]) + [1];

    [_map, _from, _to, _opaque, [_opaque] call BR_fnc_mapFill, BR_var_mapLineWidth * _metresPerPixel] call BR_fnc_drawThickSegment;
};

// the flight: route (accent), the aircraft with the time left until everyone has to jump and the last jump point
BR_fnc_drawFlight = {
    params ["_map"];

    private _metresPerPixel = [_map] call BR_fnc_mapMetresPerPixel;

    for "_i" from 1 to count BR_var_flightRoute - 1 do {
        [_map, BR_var_flightRoute select (_i - 1), BR_var_flightRoute select _i, BR_var_colorAccent,
            _metresPerPixel] call BR_fnc_drawThickLine;
    };

    if (!isNil "BR_var_flightJumpEndPos") then {
        _map drawIcon [BR_var_iconJumpEnd, BR_var_colorDanger, BR_var_flightJumpEndPos, 18, 18, 0, "Last jump", 1, 0.04, "RobotoCondensed", "right"];
    };

    if (!isNull BR_var_aircraft) then {
        private _left = 0 max ((missionNamespace getVariable ["BR_var_flightEndTime", serverTime]) - serverTime);
        private _seconds = floor (_left % 60);

        _map drawIcon [
        BR_var_iconAircraft,
        BR_var_colorAccent,
        getPosASLVisual BR_var_aircraft,
        26,
        26,
        getDirVisual BR_var_aircraft,
        format ["%1:%2%3", floor (_left / 60), ["", "0"] select (_seconds < 10), _seconds],
        1,
        0.045,
        "RobotoCondensedBold",
        "right"
        ];
    };
};

// ---- zone in 3D ----

// "Draw3D" mission event handler, only while the spectator is open (playing, the map and the GPS show the zone): the edges of the current circle (danger color) and the next safe zone (white) near the camera, as a wall
// of lines over the ground (BR_var_zoneEdgeHeights)
BR_fnc_drawZone3D = {
    if (!BR_var_showZone3D) exitWith {};

    if !(BR_var_state in ["flight", "fight"]) exitWith {};
    if (isNull (findDisplay 60492)) exitWith {};

    private _camera = positionCameraToWorld [0, 0, 0];

    BR_var_zone params ["_phase", "", "", "", "_nextCenter", "_nextRadius"];

    if (call BR_fnc_nextZoneShown) then {
        ([] call BR_fnc_zoneCurrent) params ["_center", "_radius"];

        [_center, _radius, _camera, BR_var_colorDanger] call BR_fnc_drawCircleEdge3D;
    };

    if (call BR_fnc_nextZoneShown) then {
        [_nextCenter, _nextRadius, _camera, BR_var_colorZoneNext] call BR_fnc_drawCircleEdge3D;
    };
};

// the part of a circle's edge within BR_var_zoneEdgeDrawDistance of the camera
BR_fnc_drawCircleEdge3D = {
    params ["_center", "_radius", "_camera", "_color"];

    if (_radius < 1 || {abs ((_camera distance2D _center) - _radius) > BR_var_zoneEdgeDrawDistance}) exitWith {};

    private _baseAngle = _center getDir _camera;
    private _halfArc = deg ((BR_var_zoneEdgeDrawDistance / _radius) min pi);
    private _step = deg (BR_var_zoneEdgeStep / _radius);
    private _previous = [];

    for "_angle" from (_baseAngle - _halfArc) to (_baseAngle + _halfArc) step _step do {
        private _point = [_center getPos [_radius, _angle]] call BR_fnc_groundPos;

        if (_previous isNotEqualTo []) then {
            {
                drawLine3D [_previous vectorAdd [0, 0, _x], _point vectorAdd [0, 0, _x], _color];
            } forEach BR_var_zoneEdgeHeights;
        };

        _previous = _point;
    };
};
