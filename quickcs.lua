-- QuickCS for Windower 4. Port and maintenance: Maxom (Ahlen).
-- Cutscene timing and movement-stall recovery adapted from TrueFPS by SQLCommit.
-- Upstream: https://github.com/SQLCommit/TrueFPS (MIT; see TrueFPS-LICENSE).
-- QuickCS additions include event-specific transport guards and Breaking the Ice recovery.

_addon.name = 'QuickCS'
_addon.author = 'Maxom'
_addon.version = '0.2.11'
_addon.commands = {'qcs', 'quickcs', 'quickcutscene'}
local res = require('resources')
local native, armed, background, speed = nil, false, false, nil
local auto, attempted = true, false
local zone_hold_until = 0
local function say(msg) windower.add_to_chat(207, '[QuickCS] '..msg) end
-- Protect departure and arrival cutscenes too, not just the vehicle zone.
-- IDs are from Windower resources. Keep the name fallback for other transport.
local transport_zones = {
    [1]=true,[2]=true,[3]=true,[4]=true,[32]=true,[44]=true,
    [46]=true,[47]=true,[50]=true,[53]=true,[58]=true,[59]=true,
    [220]=true,[221]=true,[223]=true,[224]=true,[225]=true,[226]=true,[227]=true,[228]=true,
    [232]=true,[236]=true,[240]=true,[246]=true,[248]=true,[249]=true,[250]=true,
}
local transport_words = {'ferry','airship','ship','barge','manaclipper',
    'phanauet channel','silver sea route','open sea route','transport'}
local function transport(id, name)
    if transport_zones[id] then return true end
    if type(name) ~= 'string' then return false end
    name=name:lower()
    for _,word in ipairs(transport_words) do
        if name:find(word,1,true) then return true end
    end
    return false
end
-- Conservative port event lists from the local retail DATs. Unknown events,
-- travel script families and transport dialogue stay at normal speed.
local ports = {
    [248] = "10,11,12,13,14,15,20,21,22,23,25,26,30,31,32,33,34,35,36,37,38,40,41,42,43,44,45,46,47,48,49,50,51,52,53,60,61,62,63,64,70,71,72,73,74,75,76,77,78,80,81,82,83,84,85,100,101,102,103,104,105,106,107,110,111,112,113,114,115,116,117,118,119,120,121,122,123,124,125,140,141,142,143,144,145,146,150,151,152,153,160,161,162,163,164,165,166,167,170,171,172,173,174,175,176,177,178,179,180,181,235,500,502,600,601,700,710,720,730,740,1100,1101,1102,1103,1104,1105,1106,1107,1108,1109,1110,1111,1112,1113,1114,1115,1116,1117,1118,1119,1120,1121,1130,1131,1132,1134,1135,1136,1142,8700,8701,8702,8703,8704,10000,10001,10002,10003,10004,10005,10006,10007,10008,10009,10010,10012,10013,10014,10015,10016,10017,10018,10019,10020,10021,10022,10025,10031,10033,10036,10037,10040,10041,10042",
    [249] = "12,13,20,21,25,35,36,37,40,41,50,51,52,59,60,61,62,63,64,65,66,67,68,69,70,71,72,73,74,75,76,78,79,80,81,82,83,84,85,86,87,88,89,90,91,92,93,94,95,96,97,98,100,101,102,103,104,105,106,110,111,112,113,114,115,120,121,122,123,124,125,126,127,128,129,130,131,132,133,135,136,137,138,139,140,141,142,143,144,190,191,192,193,194,195,196,197,235,300,301,302,303,304,305,306,307,308,309,310,311,312,313,314,315,316,317,318,319,320,321,323,324,325,326,327,328,329,330,331,334,335,341,342,343,344,345,346,347,348,349,350,351,352,353,354,361,363,364,365,366,367,368,369,370,371,372,373,374,377,378,379,381,384,385,387,388,389,390,391,392,393,394,395,397,398,399,400,401,402,403,404,405,500,502,600,650,700,800,850,900,8700,8701,8702,8703,8704,10000,10001,10002,10003,10004,10005,10006,10007,10008,10009,10010,10011,10012,10013,10014,10015,10016,10017,10018,10019,10020,10021,10022,10023,10024,10025,10026,10027,10028,10029,10030,10031,10032",
    [50] = "1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,23,24,25,27,28,29,31,32,33,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,64,65,66,67,68,69,70,76,77,78,80,81,82,83,84,85,86,87,88,89,90,104,112,120,121,122,123,124,125,130,131,132,133,140,141,142,160,161,162,163,220,221,222,223,224,225,226,227,228,229,230,231,232,236,240,242,243,244,245,246,248,249,250,251,252,253,254,255,256,257,258,259,260,261,262,263,264,265,266,267,268,270,271,272,273,274,275,276,277,278,279,280,281,282,283,284,285,286,287,288,289,500,502,503,504,505,506,508,509,510,511,512,513,514,515,516,517,518,519,520,521,522,523,524,525,526,527,528,529,530,531,532,533,534,535,536,537,538,539,540,541,542,543,544,545,546,547,548,552,553,554,555,556,557,558,559,560,561,562,563,566,567,568,569,570,572,573,574,575,576,577,578,579,580,581,585,586,587,588,589,590,591,592,593,594,595,596,600,601,602,603,604,608,610,611,612,620,622,624,625,626,627,628,629,630,631,636,637,638,639,640,641,642,643,644,645,646,647,648,650,651,652,653,654,655,656,657,658,659,660,661,662,663,664,665,666,667,668,669,670,671,672,673,674,675,676,677,678,679,680,681,682,683,684,685,686,687,688,689,690,691,692,693,694,695,696,697,698,699,700,701,702,703,704,705,706,707,710,711,712,713,714,715,716,718,720,721,722,723,730,731,732,733,734,735,736,737,738,739,740,741,742,743,744,745,746,747,748,749,750,751,752,753,760,761,762,763,770,771,772,773,774,775,776,777,778,779,780,781,782,783,784,785,786,787,788,789,790,791,792,793,794,795,796,797,799,800,801,802,803,804,805,806,807,808,809,810,811,812,813,814,815,816,817,826,827,829,830,831,832,833,834,835,836,837,838,839,840,841,842,843,844,845,846,847,848,849,850,851,852,853,854,855,856,857,858,859,860,861,862,864,865,866,867,868,869,870,871,872,873,874,875,876,877,878,879,880,881,883,885,886,887,888,890,891,892,893,898,899,900,901,903,904,906,907,909,910,912,913,914,917,922,923,924,946,947,948,949,950,951,952,964,965,966,968,969,970,971,972,973,974,975,976,979,980,981,982,983,984,985,988,989,990,991,992,993,994,1500,3002,3023,3025,3026,3027,3033,3034,3036,3092,3095,3099,3100,3101,3102,3103,3104,3105,3110,3111,3112,3131,3135,3136,3138,3140,3220,4508,4517,4526,4535,5032,5033,5034,5036,5037,5039,5047,5048,5049,5050,5051,5052,5053,5054,5055,5056,5057,5059,5060,5061,5063,5067,5068,5069,5071,5073,5075,5076,5077,5078,8500,8501,8700,8701,8702,8703,8704,11001,11002,12001,30000,30001,30002,30003,30004,30005,30006,30007,30008,30009,30010,30011,30012,30013,30014,30015,30016,30017,30018,30019,30020,30021,30022,30034",
    [53] = "1,2,3,4,7,8,9,10,11,12,13,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,36,37,220,229,236,239,240,241,242,243,244,245,246,248,250,251,252,253,254,259,260,261,262,263,264,265,266,267,268,269,270,271,272,273,274,275,276,277,278,279,280,281,282,283,285,286,287,288,290,291,292,293,294,295,296,297,298,299,300,301,302,303,304,305,307,308,309,310,311,312,313,314,315,316,317,318,319,320,321,323,324,326,327,333,334,335,336,337,338,339,340,341,342,343,1500,8500,8501,8700,8701,8702,8703,8704",
    [246] = "1,4,5,7,8,9,10,11,12,13,14,15,16,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,36,37,38,39,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,64,65,300,301,302,303,304,305,306,307,308,309,310,311,312,313,314,315,316,317,318,319,320,321,322,323,324,327,328,329,330,331,332,333,334,335,337,338,339,340,341,342,343,344,345,346,347,348,349,350,351,352,353,354,355,356,357,358,359,360,361,362,363,364,365,367,368,369,370,371,372,373,374,375,376,377,378,379,380,381,382,383,384,385,386,387,388,389,390,391,392,393,394,395,396,397,398,399,400,401,402,403,404,405,406,407,408,409,410,411,412,413,414,416,417,418,419,420,421,422,423,424,425,426,428,429,431,432,433,434,435,436,437,438,439,440,441,442,443,445,446,447,449,450,451,452,453,4508,4517,4526,4535,8700,8701,8702,8703,8704,10002,10003,10005,10006,10022,10023,10028,10029,10030,11001,11002,12001,30000,30001,30002,30003,30004,30005,30006,30007,30008,30009,30010,30011,30012,30013,30014,30015,30016,30017,30018,30019,30020,30021,30022,30034,32763",
    [232] = "1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,300,301,302,303,304,305,306,307,309,310,500,502,509,510,511,512,514,515,516,517,518,519,521,522,523,524,525,526,527,528,529,530,531,532,533,534,535,536,537,538,539,540,541,542,543,544,545,547,548,549,550,551,552,553,554,555,557,558,559,560,561,562,563,564,565,566,567,568,569,570,571,572,573,574,575,576,577,578,579,580,581,582,583,584,586,587,588,589,590,591,593,594,595,596,597,598,599,601,603,604,605,606,607,608,609,610,611,612,613,650,652,653,654,655,703,710,711,713,714,715,716,720,721,722,724,725,726,727,728,745,746,747,748,749,750,753,754,755,756,757,758,759,760,761,762,763,773,774,775,777,778,790,791,792,793,794,795,796,797,798,799,800,801,802,803,806,808,810,811,812,813,814,815,816,817,818,819,820,824,825,826,827,828,829,830,831,832,833,4508,4517,4526,4535,8700,8701,8702,8703,8704,9601,11001,11002,12001,30000,30001,30002,30003,30004,30005,30006,30007,30008,30009,30010,30011,30012,30013,30014,30015,30016,30017,30018,30019,30020,30021,30022,30023,30024,30025,30026,30034,30035,30036,30039,30040,30041,30042,30043,30044,30045,30046,30047,32718,32719,32720",
    [236] = "1,2,3,4,5,6,7,8,9,12,13,17,18,19,20,21,22,23,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,55,56,57,58,80,81,82,84,85,86,87,88,89,90,91,95,96,100,101,102,103,104,110,111,112,115,116,120,121,123,124,125,126,127,128,129,130,131,132,133,134,135,136,150,151,152,160,171,172,173,174,175,176,180,181,182,186,187,191,192,193,194,195,196,200,201,211,212,213,214,215,216,217,218,219,220,221,230,231,232,233,234,242,243,244,246,247,248,249,250,251,252,253,254,256,257,258,260,261,263,265,266,270,271,273,274,275,276,277,278,279,280,281,282,283,284,285,287,288,291,292,293,294,296,297,298,299,300,301,302,303,304,305,306,307,308,309,310,311,312,313,314,315,317,318,320,321,322,324,325,326,327,328,345,346,347,348,349,350,351,352,353,354,355,356,357,358,359,360,361,364,365,366,374,375,378,379,380,381,382,384,385,387,398,399,404,405,415,416,417,418,419,420,421,422,423,425,426,427,428,429,434,435,436,437,438,440,442,443,444,451,452,453,454,455,456,457,458,459,460,461,462,464,465,468,469,470,471,472,474,476,477,478,479,480,481,1000,1001,1002,1003,1004,1005,1006,1007,1008,1009,1010,1011,4508,4517,4526,4535,8700,8701,8702,8703,8704,9601,11001,11002,12001,30000,30001,30002,30003,30004,30005,30006,30007,30008,30009,30010,30011,30012,30013,30014,30015,30016,30017,30018,30019,30020,30021,30022,30023,30024,30025,30026,30034,30035,30036,30039,30040,30042,30043,30044,30046,30047,32711,32712,32718,32719,32720",
    [240] = "11,31,32,33,34,35,36,37,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,64,65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,80,81,83,84,85,86,87,88,89,90,91,92,93,94,96,97,98,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,123,132,133,134,135,136,137,138,139,140,141,142,143,144,145,146,147,148,149,150,151,152,153,154,155,156,157,158,159,160,161,162,163,164,165,166,167,168,169,170,171,172,173,174,175,176,177,178,179,180,181,182,183,184,187,188,189,190,191,192,193,194,195,196,197,198,199,200,201,202,206,207,208,209,210,211,212,213,214,215,216,217,218,219,220,221,222,223,224,225,226,227,228,229,230,231,232,233,234,235,236,246,248,251,253,254,255,256,257,258,259,260,261,262,263,264,265,266,267,268,269,270,271,272,273,274,275,276,277,278,279,280,281,282,283,284,285,286,288,289,290,291,292,293,294,295,296,297,298,299,300,301,302,303,305,306,307,308,309,310,311,312,313,314,315,316,317,318,319,320,321,322,325,326,327,328,329,330,331,332,333,334,335,336,337,338,339,340,342,343,344,345,346,347,348,350,351,352,353,354,355,356,357,358,359,361,362,363,364,365,366,367,368,369,370,371,372,373,374,375,376,377,378,379,380,381,382,383,384,385,386,387,388,389,390,391,392,393,394,395,396,397,398,399,400,401,402,403,404,405,406,407,408,409,410,411,412,413,414,415,416,417,418,419,420,421,422,423,424,425,426,427,428,429,430,431,432,433,434,435,436,437,438,439,440,441,442,443,444,445,446,447,448,449,450,451,452,453,454,455,456,457,458,459,460,461,462,463,464,465,466,467,468,469,470,471,472,473,474,475,476,477,478,479,480,481,482,483,484,485,486,487,488,489,490,491,492,493,494,495,496,497,498,499,500,501,502,503,504,505,506,507,508,509,510,511,512,513,514,515,516,517,518,522,523,524,525,526,527,528,529,530,531,532,533,534,535,536,537,538,539,540,541,542,543,544,545,546,547,548,549,550,551,552,553,554,555,556,557,558,559,560,561,562,563,564,565,566,567,568,569,570,571,572,573,574,575,576,577,578,579,580,581,582,583,584,585,586,587,588,589,590,591,592,593,594,595,596,597,598,599,616,617,619,620,621,622,623,624,625,626,627,628,638,640,641,653,854,855,856,857,858,873,874,875,876,877,878,879,880,881,882,883,884,885,887,889,891,892,894,895,896,898,899,900,901,902,903,906,907,908,909,913,914,915,916,924,925,933,934,935,936,937,938,939,940,1500,4508,4517,4526,4535,8500,8501,8700,8701,8702,8703,8704,9601,10000,10005,10007,10008,10009,10011,10012,10013,10014,10015,10016,10017,10018,10021,11001,11002,12001,30000,30001,30002,30003,30004,30005,30006,30007,30008,30009,30010,30011,30012,30013,30014,30015,30016,30017,30018,30019,30020,30021,30022,30023,30025,30034,30035,30036,30039,30040,30042,30043,30044,30046,30047",
    [250] = "40,41,42,44,45,46,47,48,49,50,51,52,53,54,55,56,57,60,61,62,63,64,65,66,67,68,69,70,71,72,73,75,83,84,85,86,87,88,89,90,91,92,93,94,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,117,119,121,122,123,124,125,126,127,128,129,130,131,132,133,134,135,136,137,138,139,140,141,142,143,144,145,146,147,148,149,150,151,152,153,154,155,156,157,158,159,160,161,162,163,164,165,166,167,168,169,170,172,173,174,175,176,177,178,179,180,181,182,183,184,185,186,187,188,189,190,191,192,193,194,195,196,198,199,200,201,202,203,204,205,206,207,208,209,210,211,212,213,214,215,216,217,218,219,220,221,222,223,224,225,226,227,228,229,230,231,232,233,234,235,236,237,238,239,240,241,242,243,244,245,246,247,248,249,250,251,252,253,254,255,256,257,258,259,260,262,263,264,265,266,267,268,269,270,271,272,273,274,275,276,277,278,279,280,281,282,283,284,285,286,287,288,289,290,291,292,293,294,295,296,297,298,299,300,301,302,306,312,313,314,315,316,318,319,1500,4508,4517,4526,4535,8500,8501,8700,8701,8702,8703,8704,10011,10012,10013,10015,10016,10017,11001,11002,12001",
    [2] = "1,2,44,45,4508,8500,8501,9003,9004,9005",
    [4] = "2,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,37,38,39,40,41,43,44,45,4508,6000,6001,6002,6003,6004,6005,8500,8501,9003,9004,9005",
}
for zone,ids in pairs(ports) do
    local known={}
    for id in ids:gmatch('%d+') do known[tonumber(id)]=true end
    ports[zone]=known
end
local scene
-- Keep protected travel and utility interactions at 1x, not whole zones.
local travel, checked, knownUntil
-- Exact English target names from BG Wiki's Delivery Box NPC and Auction House Rep. entries.
local service_npcs={}
for name in ([[
agatsum
atrevaux
basmus
belizieg
cavalgrinne
cefantia
cha chalco
chodopopo
comittie
cophi ricuub
dabigo
delivery specialist
digaga
diradour
djinabaha
dugga
eliot
ferocious artisan
gawful
gemmerick
ghye dachanthu
gofufu
gournaie
goyuyu
honorine
hound nose
hyesun
indika
jaded hawk
ju kamja
karlotte
kasra
kazween
kenono
khonzon
kobhi sarhigamya
kobunono
koriso-manriso
kouang
lanqueron
mabebe
malulu
mariyaam
maturiri
meinemelle
mesukiki
meumaude
micah
momoroon
nanaroon
neneroon
opococo
pakhi churhebi
paleille
palyalya
pew sahbaraef
pupuroon
rilve-hitolve
sapladrepoin
selulu
senvaleget
shama pikholo
simmie
smiling rat
sodragamm
sojan-tamjan
spasija
spirit singer
subash
sulo mouzho
suzel
terianne
ulesa
vaquelage
veujaie
weldon
wise wolf
yando-memondo
zoldba
]]):gmatch('[^\r\n]+') do
    service_npcs[name]=true
end
local function travelName(name, zone)
    if type(name)~='string' then return end
    local key=name:lower():match('^%s*(.-)%s*$')
    if key=='home point' or key:match('^home point%s*#%d+$')
        or key=='survival guide' or key=='waypoint'
        or key=='ambuscade tome' or key=='grounds tome'
        or key=='field manual' or key=='field tome' then return key end
    if service_npcs[key] or key=='auction counter' or key=='auction house'
        or key=='auction house counter' or key=='delivery box'
        or key:match('^auction counter%s*#%d+$') then return key end
    if zone==292 and (key=='ethereal ingress' or key:match('^ethereal ingress%s*#%d+$')) then
        return 'omen ethereal ingress'
    end
end
local function travelGuard(zone)
    if travel and (travel.zone~=zone or (not travel.active and os.time()>travel.untilTime)) then
        travel=nil
    end
    return travel and travel.name
end
local function policy(id,name)
    local guard=travelGuard(id)
    if guard then return 'excluded '..guard end
    if not transport(id,name) then return 'normal' end
    if not ports[id] then return 'transport' end
    if not scene or scene.zone~=id then return 'unknown' end
    if not ports[id][scene.id] then return 'protected' end
    if not scene.active and os.time()-scene.time>2 then return 'stale' end
    return 'port-event'
end
local tracing, last_trace, trace_start = false, nil, 0
local function trace(event, snapshot, before_stop)
    if not tracing then return end
    local info=windower.ffxi.get_info()
    local player=windower.ffxi.get_player()
    local id=info and info.zone
    local zone=id and res.zones[id]
    local name=zone and (zone.en or zone.english)
    local state=table.concat({tostring(id or '?'),tostring(player and player.status or '?'),
        tostring(info and info.menu_open==true),policy(id,name)..' event='..tostring(scene and scene.id or '?'),
        armed and speed..'x' or '1x'},' ')
    if snapshot and state==last_trace then return end
    last_trace=state
    local scaled,paused=0,0
    if native then local _,n,held=native.status(); scaled,paused=n or 0,held or 0 end
    say(('trace +%ds %s | zone/status/menu/guard/speed %s | scaled=%d paused=%d%s')
        :format(os.time()-trace_start,event,state,scaled,paused,before_stop and ' (before stop)' or ''))
end
-- Minilivy trace: 0x034 / Kamihr Drifts / Breaking the Ice hand-in only.
-- Never infer event 26 from a target, zone alone, or a reload mid-scene.
local ice,iceCheck
local function endIce()
    if ice and iceCheck then iceCheck(0,0) end
    ice=nil
end
local function watchIce()
    if not ice then return end
    local info=windower.ffxi.get_info()
    local p=windower.ffxi.get_player()
    if not info or not info.logged_in or info.zone~=267 or not p or
        (ice.active and (p.status~=4 or p.id~=ice.player)) or
        (not ice.active and os.time()-ice.started>3) then
        endIce()
        return
    end
    if not armed or p.status~=4 or not p.id then return end
    if not ice.active then
        if not iceCheck then
            local err
            iceCheck,err=package.loadlib(windower.addon_path..'libs/_qcsice011.dll','luaopen_qcsice')
            if not iceCheck then say('Ice recovery unavailable: '..tostring(err));endIce();return end
        end
        iceCheck(0,0)
        ice.active,ice.player=true,p.id
        trace('Breaking the Ice event 26 monitor started')
    end
    local result=iceCheck(267,26)
    if result=='Unsupported build' then say('Ice recovery unavailable on this game build.');endIce();return end
    if result:match('^released ') then
        ice.count=ice.count+1
        trace('Breaking the Ice event 26 '..result)
        if ice.count==2 then endIce() end
    end
end
local function stop()
    local was = armed
    armed, background, speed = false, false, nil
    if native then native.pulse(false) end
    return was
end
local player_index = 0
local function eligible()
    if zone_hold_until > 0 then
        if os.time() < zone_hold_until then return false end
        zone_hold_until = 0
    end
    local player = windower.ffxi.get_player()
    local info = windower.ffxi.get_info()
    local zone = info and info.zone and res.zones[info.zone]
    local name = zone and (zone.en or zone.english)
    if not (info and info.logged_in and player and player.status == 4 and type(name)=='string' and name~='') then return false end
    -- A reload mid-menu may have missed the event packet. Check the target once.
    if not checked then
        checked=true
        if not travelGuard(info.zone) and (not knownUntil or os.time()>knownUntil) then
            local target=windower.ffxi.get_mob_by_target('t')
            local key=travelName(target and target.name, info.zone)
            if key then travel={zone=info.zone,name=key,active=true} end
        end
    end
    if travelGuard(info.zone) then travel.active=true; return false end
    player_index = player.index or 0
    local mode=policy(info.zone,name)
    if mode=='port-event' then scene.active=true end
    return mode=='normal' or mode=='port-event'
end
local function get_native()
    if native then return true end
    local open,err = package.loadlib(windower.addon_path..'libs/_quickcs.dll','luaopen__quickcs')
    if not open then say('DLL unavailable: '..tostring(err)); return false end
    native = open()
    return true
end
local function start(cmd, bg, automatic)
    if not get_native() then if automatic then auto=false end; return end
    local ok, why = native.init()
    if not ok then if automatic then auto=false end; say(why..'. Left at 1x.'); return end
    armed, background, speed = true, bg, cmd
    native.pulse(true, background, speed == '6', player_index)
    trace('acceleration armed')
    if not automatic then
        say(speed..'x requested for this scene, '..(background and 'including while unfocused.' or 'foreground only.'))
    end
end
local function recalc()
    if not eligible() then
        if armed then trace('eligibility ended',false,true); stop() end
        attempted = false
        return
    end
    if armed then
        native.pulse(true, background, speed == '6', player_index)
    elseif auto and not attempted then
        attempted = true
        start('6', true, true)
    end
end
windower.register_event('addon command', function(cmd, mode)
    mode = mode and mode:lower()
    cmd = (cmd or 'status'):lower()
    if (cmd == '2' or cmd == '6') and (not mode or mode == 'bg') then
        if not eligible() then say('No eligible cutscene. Protected interactions stay at 1x.'); return end
        stop()
        attempted = true
        start(cmd, mode == 'bg', false)
    elseif cmd=='off' or cmd=='1' then
        endIce()
        auto = false
        stop(); say('Normal speed. Auto disabled until //qcs auto or addon reload.')
    elseif cmd=='auto' then
        stop()
        auto, attempted = true, false
        say('Auto 6x (including while unfocused) enabled.')
        recalc()
    elseif cmd=='trace' and (mode=='on' or mode=='off') then
        if mode=='on' then
            tracing,last_trace,trace_start=true,nil,os.time()
            trace('enabled')
        else
            trace('disabled')
            tracing,last_trace=false,nil
        end
    elseif cmd=='status' then
        local state,n,held,detail
        if native then state,n,held,detail=native.status() else state,n,held='DLL not loaded',0,0 end
        local current = armed and (speed..(background and 'x bg requested' or 'x requested')) or '1x'
        say(('v0.2.11 | %s | %s | %s | scaled calls: %d | paused calls: %d'):format(current,auto and 'auto 6x bg on' or 'auto off',state,n,held))
        local info=windower.ffxi.get_info()
        local guard=info and travelGuard(info.zone)
        if guard then say('Interaction protection: '..guard..' at 1x') end
        if detail then say('Pause counts: '..detail) end
    else
        say('Commands: //qcs auto, //qcs 2 [bg], //qcs 6 [bg], //qcs off, //qcs status, //qcs trace on/off')
    end
end)
windower.register_event('prerender', function()
    recalc()
    if ice then watchIce() end
    if tracing then trace('state changed',true) end
end)
windower.register_event('status change', function(new,old)
    if old==4 or new==4 then trace('event status '..tostring(old)..' -> '..tostring(new),false,old==4) end
    if old==4 and new~=4 then endIce(); travel,checked,knownUntil=nil,nil,nil; scene=nil; stop(); attempted=false end
end)
local function hold(seconds,reason)
    endIce()
    trace(reason,false,true)
    travel,checked,knownUntil=nil,nil,nil
    scene=nil
    stop()
    attempted = false
    zone_hold_until = os.time() + seconds
end
windower.register_event('outgoing chunk', function(id) if id==0x00D then hold(5,'transition requested') end end)
-- Read only the event metadata from Windower's original incoming chunks.
local function word(data,offset)
    if type(data)~='string' then return nil end
    local lo,hi=data:byte(offset+1,offset+2)
    if hi then return lo+256*hi end
    return nil
end
windower.register_event('incoming chunk', function(id,data,modified,injected,blocked)
    if injected or blocked then return end
    if id==0x00A or id==0x00B then
        hold(5,'transition received')
        if id==0x00A then
            trace('zone-in menu '..tostring(word(data,0x62))..'/'..tostring(word(data,0x64)))
        end
        return
    end
    if id~=0x032 and id~=0x033 and id~=0x034 then return end
    local offset=id==0x034 and 0x2A or 0x0A
    local zone,event=word(data,offset),word(data,offset+2)
    local info=windower.ffxi.get_info()
    local here=info and info.zone
    if ice then endIce() end
    if id==0x034 and here==267 and zone==267 and event==26 and auto and
        #data>=48 and os.time()>=zone_hold_until then
        ice={started=os.time(),count=0}
    end
    if here and zone==here and event then
        local npc=word(data,4)+65536*word(data,6)
        local mob=npc~=0 and windower.ffxi.get_mob_by_id(npc)
        local name=mob and mob.name
        local key=travelName(name, here)
        if not key and id==0x033 then
            local label=data:sub(17,32):match('^[^%z]*')
            key=travelName(label, here)
            if not name or name=='' then name=label end
        end
        if not key and here==292 and (not name or name=='') then
            -- Followers can receive the floor transition without a resolved NPC.
            key='unidentified omen event'
        end
        if key then
            travel={zone=here,name=key,untilTime=os.time()+3}
            if armed then stop() end
            attempted=false
        elseif mob and mob.name and mob.name~='' and not (travel and travel.active) then
            travel=nil
            knownUntil=os.time()+3
        end
    end
    if ports[here] then
        if armed then stop() end
        attempted=false
        scene=nil
        if zone==here and event then
            scene={zone=zone,id=event,time=os.time()}
        end
    end
    trace(('0x%03X zone=%s id=%s'):format(id,tostring(zone),tostring(event)))
end)
windower.register_event('zone change', function() hold(5,'zone changed') end)
windower.register_event('logout', function() hold(math.huge,'logout') end)
windower.register_event('login', function() hold(5,'login') end)
windower.register_event('unload', function() endIce(); auto=false; stop() end)


