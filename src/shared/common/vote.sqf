// Shared vote of TDM, GunGame and Sector Control (CMN_, server and client): the server runs a vote between a few
// options (e.g. maps), players vote in the dialog CMN_voteDialog (common\vote.hpp). Needs the ui lib (ui\ui.sqf) for
// the accent color.

CMN_var_voteDialogInterval = 0.25;  // dialog refresh: vote counts and remaining time
CMN_var_voteCameraLapTime = 120;    // seconds of one circle of the camera around the selected option's place

// CMN_var_vote (public): [vote id, title, option names, end serverTime, option places, closable] while a vote runs, []
// otherwise; a place is [position, size in m] (e.g. a play zone), [] for an option without one. A vote whose dialog
// opens by itself cannot be closed (no Close button, no Escape); one the players open themselves can.
if (isNil "CMN_var_vote") then {
    CMN_var_vote = [];
};

// [vote id, option index] of the player's own last vote
CMN_var_ownVote = [-1, -1];

// ---- server ----

/*
    Scheduled. Runs a vote for _duration seconds and returns the index of the winning option (most votes; a tie or no
    votes at all is decided at random). _openDialog: the dialog opens on every client. _endWhenAllVoted: ends as soon
    as every player voted. _places: per option [position, size] the camera circles while it is selected, [] for none.
    CMN_fnc_setVoteEnd can end it earlier. Publishes CMN_var_vote and CMN_var_voteCounts.
*/
CMN_fnc_runVote = {
    params ["_title", "_options", "_duration", ["_openDialog", false], ["_endWhenAllVoted", false], ["_places", []]];

    CMN_var_voteId = (missionNamespace getVariable ["CMN_var_voteId", 0]) + 1;
    CMN_var_voteChoices = createHashMap;    // player UID -> option index
    CMN_var_voteCounts = _options apply {0};
    CMN_var_voteEndTime = time + _duration;
    CMN_var_vote = [CMN_var_voteId, _title, _options, serverTime + _duration, _places, !_openDialog];
    publicVariable "CMN_var_voteCounts";
    publicVariable "CMN_var_vote";

    if (_openDialog) then {
        [] remoteExecCall ["CMN_fnc_openVoteDialog", [0, -2] select isDedicated];
    };

    waitUntil {
        sleep 0.5;
        time >= CMN_var_voteEndTime ||
        {_endWhenAllVoted && {count CMN_var_voteChoices >= count (allPlayers - (allMissionObjects "HeadlessClient_F"))}}
    };

    CMN_var_vote = [];
    publicVariable "CMN_var_vote";

    private _maxVotes = selectMax CMN_var_voteCounts;
    private _winners = [];

    {
        if (_x == _maxVotes) then {
            _winners pushBack _forEachIndex;
        };
    } forEach CMN_var_voteCounts;

    selectRandom _winners
};

// ends the running vote in _seconds; only ever moves the end forward
CMN_fnc_setVoteEnd = {
    params ["_seconds"];

    if (CMN_var_vote isEqualTo [] || {time + _seconds >= CMN_var_voteEndTime}) exitWith {};

    CMN_var_voteEndTime = time + _seconds;
    CMN_var_vote set [3, serverTime + _seconds];
    publicVariable "CMN_var_vote";
};

// remoteExecCall by a client: one vote per player, a new vote replaces the old one
CMN_fnc_castVote = {
    params ["_player", "_voteId", "_index"];

    if (
        isNull _player ||
        {CMN_var_vote isEqualTo []} ||
        {_voteId != (CMN_var_vote select 0)} ||
        {_index < 0} ||
        {_index >= count CMN_var_voteCounts}
    ) exitWith {};

    CMN_var_voteChoices set [getPlayerUID _player, _index];
    CMN_var_voteCounts = CMN_var_voteCounts apply {0};

    {
        CMN_var_voteCounts set [_y, (CMN_var_voteCounts select _y) + 1];
    } forEach CMN_var_voteChoices;

    publicVariable "CMN_var_voteCounts";
};

// ---- client ----

// opens the vote dialog while a vote runs; it refreshes itself and closes when the vote ends
CMN_fnc_openVoteDialog = {
    if (!hasInterface || {CMN_var_vote isEqualTo []} || {!isNull (uiNamespace getVariable ["CMN_voteDialog", displayNull])}) exitWith {};

    createDialog "CMN_voteDialog";
    [] spawn CMN_fnc_voteDialogLoop;
};

CMN_fnc_voteDialogLoop = {
    disableSerialization;
    private _display = uiNamespace getVariable ["CMN_voteDialog", displayNull];
    if (isNull _display) exitWith {};

    private _titleCtrl = _display displayCtrl 7401;
    private _listCtrl = _display displayCtrl 7402;

    (_display displayCtrl 7404) ctrlShow (CMN_var_vote param [5, true]);

    CMN_var_vote params ["_voteId", "_title", "_options"];

    {
        _listCtrl lbAdd _x;
    } forEach _options;

    // also points the camera at the first option (onLBSelChanged)
    _listCtrl lbSetCurSel 0;

    private _shownState = [];

    waitUntil {
        if (isNull _display) exitWith {true};

        if (CMN_var_vote isEqualTo [] || {(CMN_var_vote select 0) != _voteId}) exitWith {
            _display closeDisplay 2;
            true
        };

        private _ownVote = [-1, CMN_var_ownVote select 1] select ((CMN_var_ownVote select 0) == _voteId);
        private _state = [ceil (((CMN_var_vote select 3) - serverTime) max 0), +CMN_var_voteCounts, _ownVote];

        // texts only change with the counts, the own vote or the remaining seconds
        if (_state isNotEqualTo _shownState) then {
            _shownState = _state;
            _state params ["_seconds", "_counts"];

            _titleCtrl ctrlSetText format ["%1 (%2 s)", _title, _seconds];

            {
                _listCtrl lbSetText [_forEachIndex, format ["%1 (%2)", _x, _counts param [_forEachIndex, 0]]];
                _listCtrl lbSetColor [_forEachIndex, [[1, 1, 1, 1], ["accent"] call UI_fnc_color] select (_forEachIndex == _ownVote)];
            } forEach _options;
        };

        sleep CMN_var_voteDialogInterval;
        false
    };
};

// ---- camera over the selected option's place (client) ----

/*
    The camera circles high above _place ([position, size]), as the Sector Control end screen does around the play
    area; another place moves the circle there. No place: the camera stays where it is.
*/
CMN_fnc_voteCameraFocus = {
    params [["_place", []]];

    if (_place isEqualTo []) exitWith {};

    _place params ["_position", "_size"];

    private _center = [_position select 0, _position select 1, 0];
    private _radius = 150 max ((0.6 * _size) min 2000);

    if (isNil "CMN_var_voteCamera") then {
        private _camera = "camera" camCreate (_center vectorAdd [0, _radius, 0.4 * _radius]);

        _camera cameraEffect ["internal", "back"];
        camUseNVG (sunOrMoon < 0.5);
        showCinemaBorder false;
        // a black screen of the mode (loading, round end) would hide it
        cutText ["", "PLAIN", 0, true];

        CMN_var_voteCamera = [_camera, _center, _radius, 0.4 * _radius, diag_tickTime];
        CMN_var_voteCameraEh = addMissionEventHandler ["EachFrame", {call CMN_fnc_updateVoteCamera}];
    } else {
        CMN_var_voteCamera set [1, _center];
        CMN_var_voteCamera set [2, _radius];
        CMN_var_voteCamera set [3, 0.4 * _radius];
    };
};

// each frame: the next position on the circle, at the same height above sea level all around but at least 30 m above
// the ground below it, looking at the centre
CMN_fnc_updateVoteCamera = {
    CMN_var_voteCamera params ["_camera", "_center", "_radius", "_height", "_startTime"];

    private _angle = 360 * (diag_tickTime - _startTime) / CMN_var_voteCameraLapTime;
    private _pos = _center vectorAdd [_radius * sin _angle, _radius * cos _angle, 0];
    _pos set [2, 30 max (((getTerrainHeightASL _center) + _height) - (getTerrainHeightASL _pos))];

    _camera camSetPos _pos;
    _camera camSetTarget _center;
    _camera camCommit 0;
};

// the dialog closed (vote over or closed by the player): back to the player's view
CMN_fnc_stopVoteCamera = {
    if (isNil "CMN_var_voteCamera") exitWith {};

    removeMissionEventHandler ["EachFrame", CMN_var_voteCameraEh];

    private _camera = CMN_var_voteCamera select 0;
    _camera cameraEffect ["terminate", "back"];
    camDestroy _camera;
    camUseNVG false;

    CMN_var_voteCamera = nil;
};

// the dialog opens (true) or closes: a mode hides its own interface meanwhile (CMN_fnc_onVoteDialog, if it sets one)
CMN_fnc_voteDialogShown = {
    params ["_shown"];

    // no loading text behind the dialog (common\view.sqf, where the mode has it)
    if (_shown && {!isNil "CMN_fnc_hideCenterText"}) then {
        call CMN_fnc_hideCenterText;
    };

    if (!isNil "CMN_fnc_onVoteDialog") then {
        [_shown] call CMN_fnc_onVoteDialog;
    };
};

// "KeyDown" of the dialog: Escape closes a vote the player opened himself (CMN_var_vote select 5); during one that
// opened by itself it opens the game's pause menu over the dialog. The engine leaves the mission only when the pause
// menu closes with its Abort button (exit code 104) over the mission display (46): over the dialog that is passed on
// there (CMN_fnc_abortMission).
CMN_fnc_voteDialogKeyDown = {
    params ["_display", "_key"];

    if (_key != 1 || {CMN_var_vote param [5, true]}) exitWith {false};

    private _pauseMenu = _display createDisplay (["RscDisplayInterrupt", "RscDisplayMPInterrupt"] select isMultiplayer);

    _pauseMenu displayAddEventHandler ["Unload", {
        params ["", "_exitCode"];

        if (_exitCode == 104) then {
            [] spawn CMN_fnc_abortMission;
        };
    }];

    true
};

// scheduled: leaves the mission as the pause menu's Abort does, from under the vote dialog: the dialog closes, then a
// pause menu over the mission display closes with the Abort exit code
CMN_fnc_abortMission = {
    disableSerialization;

    (uiNamespace getVariable ["CMN_voteDialog", displayNull]) closeDisplay 2;
    waitUntil {isNull (uiNamespace getVariable ["CMN_voteDialog", displayNull])};

    ((findDisplay 46) createDisplay (["RscDisplayInterrupt", "RscDisplayMPInterrupt"] select isMultiplayer)) closeDisplay 104;
};

// "Vote" button / double click: votes for the selected option
CMN_fnc_voteSelected = {
    private _display = uiNamespace getVariable ["CMN_voteDialog", displayNull];
    private _index = lbCurSel (_display displayCtrl 7402);

    if (_index < 0 || {CMN_var_vote isEqualTo []}) exitWith {};

    private _voteId = CMN_var_vote select 0;
    CMN_var_ownVote = [_voteId, _index];
    [player, _voteId, _index] remoteExecCall ["CMN_fnc_castVote", 2];
};
