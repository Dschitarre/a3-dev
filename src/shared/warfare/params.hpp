class thirdPerson {
    title = "Third Person";
    values[] = {0, 1};
    texts[] = {"Disabled", "Enabled"};
    default = 1;
};
CMN_PARAM_KILL_CAM
CMN_PARAM_VOTE_TIME
CMN_PARAM_FRIENDLY_FIRE
class weather {
    title = "Weather";
    values[] = {0, 1, 2, 3, 4, 5};
    texts[] = {"Dynamic", "Dynamic Foggy", "Sun", "Clouds", "Storm", "Rain"};
    default = 0;
};
class skipNight {
    title = "Skip Night";
    values[] = {0, 1};
    texts[] = {"Disabled", "Enabled"};
    default = 0;
};
class spawnVehiclesOnSectors {
    title = "Spawn Vehicles On Sectors";
    values[] = {0, 1, 2};
    texts[] = {"Disabled", "Enabled", "Only on huge maps"};
    default = 2;
};
class spawnVehicles {
    title = "Spawn Vehicles (Mobile Respawn)";
    values[] = {0, 1};
    texts[] = {"Auto (by map size)", "Off"};
    default = 0;
};
class startTime {
    title = "Start Time";
    values[] = {0, 1, 2, 3};
    texts[] = {"Morning", "Noon", "Evening", "Night"};
    default = 0;
};
class timeMultiplierDay {
    title = "Time Multiplier (Day)";
    values[] = {0, 1, 2, 3, 4, 5, 6};
    texts[] = {"0.1", "1", "10", "20", "40", "80", "120"};
    default = 2;
};
class timeMultiplierNight {
    title = "Time Multiplier (Night)";
    values[] = {0, 1, 2, 3, 4, 5, 6};
    texts[] = {"0.1", "1", "10", "20", "40", "80", "120"};
    default = 6;
};
class sectorCapturedMessages {
    title = "'Sector captured' messages";
    values[] = {0, 1, 2};
    texts[] = {"Disabled", "Notification", "Systemchat"};
    default = 0;
};
class thermalVision {
    title = "Thermal Vision";
    values[] = {0, 1};
    texts[] = {"Disabled", "Enabled"};
    default = 1;
};
class vehicleDamage {
    title = "Launcher/High Caliber (> 12.7 mm) Damage";
    values[] = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9};
    texts[] = {"10%", "20%", "30%", "40%", "50%", "60%", "70%", "80%", "90%", "100%"};
    default = 4;
};
class progressStorage {
    title = "Save XP / Rank / Perks / Statistics";
    values[] = {0, 1};
    texts[] = {"Client (default)", "Server"};
    default = 0;
};
class mapSize {
    title = "Map Size (Random Map)";
    values[] = {0, 1, 2, 3, 4};
    texts[] = {"Auto", "Small", "Medium", "Large", "Huge"};
    default = 0;
};
class randomMapByPlayers {
    title = "Random Map: Size By Player Count";
    values[] = {0, 1};
    texts[] = {"Disabled", "Enabled"};
    default = 0;
};
// minutes an average round lasts (the leading side holds about half of the sectors); 0 Auto: by the play zone area
class roundDuration {
    title = "Round duration (average)";
    values[] = {0, 15, 20, 30, 45, 60, 90, 120, 180};
    texts[] = {"Auto (by map size)", "15 minutes", "20 minutes", "30 minutes", "45 minutes", "60 minutes", "90 minutes", "120 minutes", "180 minutes"};
    default = 0;
};
class respawnTime {
    title = "Respawn Time";
    values[] = {3, 5, 10, 15, 20, 30, 45, 60};
    texts[] = {"3 seconds", "5 seconds", "10 seconds", "15 seconds", "20 seconds", "30 seconds", "45 seconds", "60 seconds"};
    default = 10;
};
// 0 Auto: 30 s on the smallest to 5 min on the largest maps
class spawnVehicleRespawnTime {
    title = "Mobile Respawn Vehicle Respawn Time";
    values[] = {0, 30, 60, 120, 180, 300, 600};
    texts[] = {"Auto (by map size)", "30 seconds", "1 minute", "2 minutes", "3 minutes", "5 minutes", "10 minutes"};
    default = 0;
};
class vehicleSpawnCooldown {
    title = "Vehicle Spawn Cooldown";
    values[] = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9};
    texts[] = {"1 minutes", "2 minutes", "3 minutes", "4 minutes", "5 minutes", "6 minutes", "7 minutes","8 minutes", "9 minutes", "10 minutes"};
    default = 4;
};
