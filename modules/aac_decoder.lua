local env = ...
local ctx = env

local pi = math.pi
local cos = math.cos
local sin = math.sin
local sqrt = math.sqrt
local floor = math.floor
local abs = math.abs
local clamp = math.clamp
local bufCreate = buffer.create
local bufRead8 = buffer.readu8
local bufWriteI16 = buffer.writei16
local bufWriteU16 = buffer.writeu16
local bufWriteU32 = buffer.writeu32
local bufWriteStr = buffer.writestring
local bufToStr = buffer.tostring

local POW2 = table.create(34)
for i = 0, 33 do POW2[i + 1] = 2 ^ i end

local function buildAll()
	local D = {}

	D.sfCodes = {
		262120,262118,262119,262117,524277,524273,524269,524278,524270,524271,
		524272,524284,524285,524287,524286,524279,524280,524283,524281,262116,
		524282,262115,131055,131056,65525,131054,65522,65523,65524,65521,32758,
		32759,16377,16373,16375,16371,16374,16370,8183,8181,4089,4087,4086,2041,
		4084,2040,1017,1015,1013,504,503,250,248,246,121,58,56,26,11,4,0,10,12,
		27,57,59,120,122,247,249,502,505,1012,1014,1016,2037,2036,2038,2039,
		4085,4088,8180,8182,8184,16376,16372,65520,32756,65526,32757,262114,
		524249,524250,524251,524252,524253,524254,524248,524242,524243,524244,
		524245,524246,524274,524255,524263,524264,524265,524266,524267,524262,
		524256,524257,524258,524259,524260,524261,524247,524268,524276,524275
	}
	D.sfBits = {
		18,18,18,18,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,18,19,18,17,
		17,16,17,16,16,16,16,15,15,14,14,14,14,14,14,13,13,12,12,12,11,12,11,
		10,10,10,9,9,8,8,8,7,6,6,5,4,3,1,4,4,5,6,6,7,7,8,8,9,9,10,10,10,11,
		11,11,11,12,12,13,13,13,14,14,16,15,16,15,18,19,19,19,19,19,19,19,19,
		19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19
	}

	D.hc1 = {
		2040,497,2045,1013,104,1008,2039,492,2037,1009,114,1012,116,17,118,491,
		108,1014,2044,481,2033,496,97,502,2034,490,2043,498,105,493,119,23,111,
		486,100,485,103,21,98,18,0,20,101,22,109,489,99,484,107,19,113,483,112,
		499,2046,487,2035,495,96,494,2032,482,2042,1011,106,488,117,16,115,500,
		110,1015,2038,480,2041,1010,102,501,2047,503,2036
	}
	D.hb1 = {
		11,9,11,10,7,10,11,9,11,10,7,10,7,5,7,9,7,10,11,9,11,9,7,9,11,9,11,9,
		7,9,7,5,7,9,7,9,7,5,7,5,1,5,7,5,7,9,7,9,7,5,7,9,7,9,11,9,11,9,7,9,11,
		9,11,10,7,9,7,5,7,9,7,10,11,9,11,10,7,9,11,9,11
	}

	D.hc2 = {
		499,111,509,235,35,234,503,232,506,242,45,112,32,6,43,110,40,233,505,
		102,248,231,27,241,500,107,501,236,42,108,44,10,39,103,26,245,36,8,31,9,
		0,7,29,11,48,239,28,100,30,12,41,243,47,240,508,113,498,244,33,230,247,
		104,504,238,34,101,49,2,38,237,37,106,507,114,510,105,46,246,511,109,502
	}
	D.hb2 = {
		9,7,9,8,6,8,9,8,9,8,6,7,6,5,6,7,6,8,9,7,8,8,6,8,9,7,9,8,6,7,6,5,6,7,
		6,8,6,5,6,5,3,5,6,5,6,8,6,7,6,5,6,8,6,8,9,7,9,8,6,8,8,7,9,8,6,7,6,4,
		6,8,6,7,9,7,9,7,6,8,9,7,9
	}

	D.hc3 = {
		0,9,239,11,25,240,491,486,1010,10,53,495,52,55,489,493,487,1011,494,
		1005,8186,492,498,2041,2040,1016,4088,8,56,1014,54,117,1009,1003,1004,
		4084,24,118,2036,57,116,1007,499,500,2038,488,1002,8188,242,497,4091,
		1013,2035,4092,238,1015,32766,496,2037,32765,8187,16378,65535,241,1008,
		16380,490,1006,16379,4086,4090,32764,2034,4085,65534,1012,2039,32763,
		4087,4089,32762
	}
	D.hb3 = {
		1,4,8,4,5,8,9,9,10,4,6,9,6,6,9,9,9,10,9,10,13,9,9,11,11,10,12,4,6,10,
		6,7,10,10,10,12,5,7,11,6,7,10,9,9,11,9,10,13,8,9,12,10,11,12,8,10,15,
		9,11,15,13,14,16,8,10,14,9,10,14,12,12,15,11,12,16,10,11,15,12,12,15
	}

	D.hc4 = {
		7,22,246,24,8,239,495,243,2040,25,23,237,21,1,226,240,112,1008,494,241,
		2042,238,228,1010,2038,1007,2045,5,20,242,9,4,229,244,232,1012,6,2,231,
		3,0,107,227,105,499,235,230,1014,110,106,500,1004,496,1017,245,236,2043,
		234,111,1015,2041,1011,4095,233,109,1016,108,104,501,1006,498,2036,2039,
		1009,4094,1005,497,2037,2046,1013,2044
	}
	D.hb4 = {
		4,5,8,5,4,8,9,8,11,5,5,8,5,4,8,8,7,10,9,8,11,8,8,10,11,10,11,4,5,8,4,
		4,8,8,8,10,4,4,8,4,4,7,8,7,9,8,8,10,7,7,9,10,9,10,8,8,11,8,7,10,11,10,
		12,8,7,10,7,7,9,10,9,11,11,10,12,10,9,11,11,10,11
	}

	D.hc5 = {
		8191,4087,2036,2024,1009,2030,2041,4088,8189,4093,2033,1000,488,240,492,
		1006,2034,4090,4084,1007,498,232,112,236,496,1002,2035,2027,491,234,26,8,
		25,238,495,2029,1008,242,115,11,0,10,113,243,2025,2031,494,239,24,9,27,
		235,489,2028,2038,1003,499,237,114,233,497,1005,2039,4086,2032,1001,493,
		241,490,1004,2040,4089,8188,4092,4085,2026,1011,1010,2037,4091,8190
	}
	D.hb5 = {
		13,12,11,11,10,11,11,12,13,12,11,10,9,8,9,10,11,12,12,10,9,8,7,8,9,10,
		11,11,9,8,5,4,5,8,9,11,10,8,7,4,1,4,7,8,11,11,9,8,5,4,5,8,9,11,11,10,
		9,8,7,8,9,10,11,12,11,10,9,8,9,10,11,12,13,12,12,11,10,10,11,12,13
	}

	D.hc6 = {
		2046,1021,497,491,500,490,496,1020,2045,1014,485,234,108,113,104,240,486,
		1015,499,239,50,39,40,38,49,235,503,488,111,46,8,4,6,41,107,494,495,114,
		45,2,0,3,47,115,506,487,110,43,7,1,5,44,109,492,505,238,48,36,42,37,51,
		236,498,1016,484,237,106,112,105,116,241,1018,2047,1017,502,493,504,489,
		501,1019,2044
	}
	D.hb6 = {
		11,10,9,9,9,9,9,10,11,10,9,8,7,7,7,8,9,10,9,8,6,6,6,6,6,8,9,9,7,6,4,
		4,4,6,7,9,9,7,6,4,4,4,6,7,9,9,7,6,4,4,4,6,7,9,9,8,6,6,6,6,6,8,9,10,9,
		8,7,7,7,7,8,10,11,10,9,9,9,9,9,10,11
	}

	D.hc7 = {
		0,5,55,116,242,491,1005,2039,4,12,53,113,236,238,494,501,54,52,114,234,
		241,489,499,1013,115,112,235,240,497,496,1004,1018,243,237,488,495,1007,
		1009,1017,2043,493,239,490,498,1011,1016,2041,2044,1006,492,500,1012,
		1015,2040,4093,4094,2038,1008,1010,1014,2042,2045,4092,4095
	}
	D.hb7 = {
		1,3,6,7,8,9,10,11,3,4,6,7,8,8,9,9,6,6,7,8,8,9,9,10,7,7,8,8,9,9,10,10,
		8,8,9,9,10,10,10,11,9,8,9,9,10,10,11,11,10,9,9,10,10,11,12,12,11,10,10,
		10,11,11,12,12
	}

	D.hc8 = {
		14,5,16,48,111,241,506,1022,3,0,4,18,44,106,117,248,15,2,6,20,46,105,
		114,245,47,17,19,42,50,108,236,250,113,43,45,49,109,112,242,505,239,104,
		51,107,110,238,249,1020,504,116,115,237,240,246,502,509,1021,243,244,247,
		503,507,508,1023
	}
	D.hb8 = {
		5,4,5,6,7,8,9,10,4,3,4,5,6,7,7,8,5,4,4,5,6,7,7,8,6,5,5,6,6,7,8,8,7,6,
		6,6,7,7,8,9,8,7,6,7,7,8,8,10,9,7,7,8,8,8,9,9,10,8,8,8,9,9,9,10
	}

	D.hc9 = {
		0,5,55,231,478,974,985,1992,1997,4040,4061,8164,8172,4,12,53,114,234,237,
		482,977,979,992,2008,4047,4053,54,52,113,232,236,481,975,989,987,2000,
		4039,4052,4068,230,112,233,477,483,978,988,1996,1994,2014,4056,4074,8155,
		479,235,476,486,981,990,1995,2013,2012,4045,4066,4071,8161,976,480,484,
		982,1989,2001,2011,4050,2016,4057,4075,8163,8169,1988,485,983,1990,1999,
		2010,4043,4058,4067,4073,8166,8179,8183,2003,984,993,2004,2009,4051,4062,
		8157,8153,8162,8170,8177,8182,2002,980,986,1991,2007,2018,4046,4059,8152,
		8174,16368,8180,16370,2017,991,1993,2006,4042,4048,4069,4070,8171,8175,
		16371,16372,16373,4064,1998,2005,4038,4049,4065,8160,8168,8176,16369,
		16376,16374,32764,4072,2015,4041,4055,4060,8156,8159,8173,8181,16377,
		16379,32765,32766,8167,4044,4054,4063,8158,8154,8165,8178,16378,16375,
		16380,16381,32767
	}
	D.hb9 = {
		1,3,6,8,9,10,10,11,11,12,12,13,13,3,4,6,7,8,8,9,10,10,10,11,12,12,6,6,
		7,8,8,9,10,10,10,11,12,12,12,8,7,8,9,9,10,10,11,11,11,12,12,13,9,8,9,9,
		10,10,11,11,11,12,12,12,13,10,9,9,10,11,11,11,12,11,12,12,13,13,11,9,10,
		11,11,11,12,12,12,12,13,13,13,11,10,10,11,11,12,12,13,13,13,13,13,13,11,
		10,10,11,11,11,12,12,13,13,14,13,14,11,10,11,11,12,12,12,12,13,13,14,14,
		14,12,11,11,12,12,12,13,13,13,14,14,14,15,12,11,12,12,12,13,13,13,13,14,
		14,15,15,13,12,12,12,13,13,13,13,14,14,14,14,15
	}

	D.hc10 = {
		34,8,29,38,95,211,463,976,983,1005,2032,2038,4093,7,0,1,9,32,84,96,213,
		220,468,973,990,2023,28,2,6,12,30,40,91,205,217,462,476,985,1009,37,11,
		10,13,36,87,97,204,221,460,478,979,999,93,33,31,35,39,89,100,216,223,466,
		482,989,1006,209,85,41,86,88,98,206,224,226,474,980,995,2027,457,94,90,
		92,99,202,218,455,458,480,987,1000,2028,483,210,203,208,215,219,454,469,
		472,970,986,2026,2033,481,212,207,214,222,225,464,470,977,981,1010,2030,
		2043,1001,461,456,459,465,471,479,975,992,1007,2022,2040,4090,1003,477,
		467,473,475,978,972,988,1002,2029,2035,2041,4089,2034,974,484,971,984,
		982,994,997,2024,2036,2037,2039,4091,2042,1004,991,993,996,998,1008,2025,
		2031,4088,4094,4092,4095
	}
	D.hb10 = {
		6,5,6,6,7,8,9,10,10,10,11,11,12,5,4,4,5,6,7,7,8,8,9,10,10,11,6,4,5,5,
		6,6,7,8,8,9,9,10,10,6,5,5,5,6,7,7,8,8,9,9,10,10,7,6,6,6,6,7,7,8,8,9,9,
		10,10,8,7,6,7,7,7,8,8,8,9,10,10,11,9,7,7,7,7,8,8,9,9,9,10,10,11,9,8,8,
		8,8,8,9,9,9,10,10,11,11,9,8,8,8,8,8,9,9,10,10,10,11,11,10,9,9,9,9,9,9,
		10,10,10,11,11,12,10,9,9,9,9,10,10,10,10,11,11,11,12,11,10,9,10,10,10,
		10,10,11,11,11,11,12,11,10,10,10,10,10,10,11,11,12,12,12,12
	}

	D.hc11 = {
		0,6,25,61,156,198,423,912,962,991,2022,2035,4091,2028,4090,4094,910,5,1,
		8,20,55,66,146,175,401,421,437,926,960,930,973,2006,174,23,7,9,24,57,64,
		142,163,184,409,428,449,945,918,958,970,157,60,21,22,26,59,68,145,165,
		190,406,430,441,929,913,933,981,148,154,54,56,58,65,140,155,176,195,414,
		427,444,927,911,937,975,147,191,62,63,67,69,158,167,185,404,418,442,451,
		934,935,955,980,159,416,143,141,144,152,166,182,196,415,431,447,921,959,
		948,969,999,168,438,171,164,170,178,194,197,408,420,440,908,932,964,966,
		989,1000,173,943,402,189,188,398,407,410,419,433,909,920,951,979,977,987,
		2013,180,990,425,411,412,417,426,429,435,907,946,952,974,993,992,2002,
		2021,183,2019,443,424,422,432,434,439,923,922,954,949,982,2007,996,2008,
		2026,186,2024,928,445,436,906,452,914,938,944,956,983,2004,2012,2011,
		2005,2032,193,2043,968,931,917,925,940,942,965,984,994,998,2020,2023,2016,
		2025,2039,400,2034,915,446,448,916,919,941,963,961,978,2010,2009,2015,
		2027,2036,2042,405,2040,957,924,939,936,947,953,976,995,997,2018,2014,
		2029,2033,2041,2044,403,4093,988,950,967,972,971,985,986,2003,2017,2030,
		2031,2037,2038,4092,4095,413,450,181,161,150,151,149,153,160,162,172,169,
		177,179,187,192,399,4
	}
	D.hb11 = {
		4,5,6,7,8,8,9,10,10,10,11,11,12,11,12,12,10,5,4,5,6,7,7,8,8,9,9,9,10,
		10,10,10,11,8,6,5,5,6,7,7,8,8,8,9,9,9,10,10,10,10,8,7,6,6,6,7,7,8,8,8,
		9,9,9,10,10,10,10,8,8,7,7,7,7,8,8,8,8,9,9,9,10,10,10,10,8,8,7,7,7,7,8,
		8,8,9,9,9,9,10,10,10,10,8,9,8,8,8,8,8,8,8,9,9,9,10,10,10,10,10,8,9,8,8,
		8,8,8,8,9,9,9,10,10,10,10,10,10,8,10,9,8,8,9,9,9,9,9,10,10,10,10,10,10,
		11,8,10,9,9,9,9,9,9,9,10,10,10,10,10,10,11,11,8,11,9,9,9,9,9,9,10,10,
		10,10,10,11,10,11,11,8,11,10,9,9,10,9,10,10,10,10,10,11,11,11,11,11,8,
		11,10,10,10,10,10,10,10,10,10,10,11,11,11,11,11,9,11,10,9,9,10,10,10,10,
		10,10,11,11,11,11,11,11,9,11,10,10,10,10,10,10,10,10,10,11,11,11,11,11,
		11,9,12,10,10,10,10,10,10,10,11,11,11,11,11,11,12,12,9,9,8,8,8,8,8,8,8,
		8,8,8,8,8,8,8,9,5
	}

	D.longBands96 = {
		0,4,8,12,16,20,24,28,32,36,40,44,48,52,56,64,72,80,88,96,108,120,132,
		144,156,172,188,212,240,276,320,384,448,512,576,640,704,768,832,896,960,
		1024
	}
	D.longBands64 = {
		0,4,8,12,16,20,24,28,32,36,40,44,48,52,56,64,72,80,88,100,112,124,140,
		156,172,192,216,240,268,304,344,384,424,464,504,544,584,624,664,704,744,
		784,824,864,904,944,984,1024
	}
	D.longBands48 = {
		0,4,8,12,16,20,24,28,32,36,40,48,56,64,72,80,88,96,108,120,132,144,160,
		176,196,216,240,264,292,320,352,384,416,448,480,512,544,576,608,640,672,
		704,736,768,800,832,864,896,928,1024
	}
	D.longBands32 = {
		0,4,8,12,16,20,24,28,32,36,40,48,56,64,72,80,88,96,108,120,132,144,160,
		176,196,216,240,264,292,320,352,384,416,448,480,512,544,576,608,640,672,
		704,736,768,800,832,864,896,928,960,992,1024
	}
	D.longBands24 = {
		0,4,8,12,16,20,24,28,32,36,40,44,52,60,68,76,84,92,100,108,116,124,136,
		148,160,172,188,204,220,240,260,284,308,336,364,396,432,468,508,552,600,
		652,704,768,832,896,960,1024
	}
	D.longBands16 = {
		0,8,16,24,32,40,48,56,64,72,80,88,100,112,124,136,148,160,172,184,196,
		212,228,244,260,280,300,320,344,368,396,424,456,492,532,572,616,664,716,
		772,832,896,960,1024
	}
	D.longBands8 = {
		0,12,24,36,48,60,72,84,96,108,120,132,144,156,172,188,204,220,236,252,
		268,288,308,328,348,372,396,420,448,476,508,544,580,620,664,712,764,820,
		880,944,1024
	}

	D.shortBands96 = {0,4,8,12,16,20,24,32,40,48,64,92,128}
	D.shortBands48 = {0,4,8,12,16,20,28,36,44,56,68,80,96,112,128}
	D.shortBands24 = {0,4,8,12,16,20,24,28,36,44,52,64,76,92,108,128}
	D.shortBands16 = {0,4,8,12,16,20,24,28,32,40,48,60,72,88,108,128}
	D.shortBands8 = {0,4,8,12,16,20,24,28,36,44,52,60,72,88,108,128}

	D.numLongBands = {41,41,47,49,49,51,47,47,43,43,43,40,40}
	D.numShortBands = {12,12,12,14,14,14,15,15,15,15,15,15,15}
	D.tnsMaxLong = {31,31,34,40,42,51,46,46,42,42,42,39,39}
	D.tnsMaxShort = {9,9,10,14,14,14,14,14,14,14,14,14,14}

	D.tnsCoef = {
		{0,-0.43388373,-0.7818315,-0.9749279,0.98480773,0.86602539,0.64278758,0.34202015},
		{0,-0.2079117,-0.40673664,-0.58778524,-0.74314481,-0.86602539,-0.95105654,-0.99452192,
		 0.99573416,0.96182561,0.8951633,0.7980172,0.67369562,0.52643216,0.36124167,0.18374951},
		{0,-0.43388373,0.64278758,0.34202015},
		{0,-0.2079117,-0.40673664,-0.58778524,0.67369562,0.52643216,0.36124167,0.18374951},
	}

	local RATE_TABLE = {96000,88200,64000,48000,44100,32000,24000,22050,16000,12000,11025,8000,7350}

	local CB_DIM = {4,4,4,4,2,2,2,2,2,2,2}
	local CB_UNSIGNED = {false,false,true,true,false,false,true,true,true,true,true}
	local CB_MOD = {3,3,3,3,9,9,8,8,13,13,17}

	local function constructTree(codes, bits)
		local zero, one, nodeCount = {0}, {0}, 1
		for sym = 1, #codes do
			local code, len, node = codes[sym], bits[sym], 1
			for b = len - 1, 0, -1 do
				local bit = (code // POW2[b + 1]) % 2
				if b == 0 then
					if bit == 0 then zero[node] = -sym else one[node] = -sym end
				else
					local child = bit == 0 and zero[node] or one[node]
					if not child or child == 0 then
						nodeCount += 1
						zero[nodeCount] = 0
						one[nodeCount] = 0
						if bit == 0 then zero[node] = nodeCount
						else one[node] = nodeCount end
						child = nodeCount
					end
					node = child
				end
			end
		end
		return zero, one
	end

	local sfZero, sfOne = constructTree(D.sfCodes, D.sfBits)

	local allC = {D.hc1,D.hc2,D.hc3,D.hc4,D.hc5,D.hc6,D.hc7,D.hc8,D.hc9,D.hc10,D.hc11}
	local allB = {D.hb1,D.hb2,D.hb3,D.hb4,D.hb5,D.hb6,D.hb7,D.hb8,D.hb9,D.hb10,D.hb11}
	local cbZero, cbOne, cbValues = {}, {}, {}
	for cb = 1, 11 do
		cbZero[cb], cbOne[cb] = constructTree(allC[cb], allB[cb])
		local dim = CB_DIM[cb]
		local mod = CB_MOD[cb]
		local off = CB_UNSIGNED[cb] and 0 or (mod - 1) // 2
		local vals = {}
		for idx = 0, #allC[cb] - 1 do
			if dim == 4 then
				vals[idx * 4 + 1] = idx // 27 - off
				vals[idx * 4 + 2] = (idx // 9) % 3 - off
				vals[idx * 4 + 3] = (idx // 3) % 3 - off
				vals[idx * 4 + 4] = idx % 3 - off
			else
				vals[idx * 2 + 1] = idx // mod - off
				vals[idx * 2 + 2] = idx % mod - off
			end
		end
		cbValues[cb] = vals
	end

	local FOURTHIRDS = table.create(8192)
	for i = 0, 8191 do FOURTHIRDS[i + 1] = i ^ (4 / 3) end

	local GAIN_LUT = table.create(256)
	for i = 0, 255 do GAIN_LUT[i + 1] = 2 ^ (0.25 * (i - 100)) end

	local LONG_BANDS = {
		D.longBands96, D.longBands96, D.longBands64,
		D.longBands48, D.longBands48, D.longBands32,
		D.longBands24, D.longBands24, D.longBands16,
		D.longBands16, D.longBands16, D.longBands8, D.longBands8,
	}
	local SHORT_BANDS = {
		D.shortBands96, D.shortBands96, D.shortBands96,
		D.shortBands48, D.shortBands48, D.shortBands48,
		D.shortBands24, D.shortBands24, D.shortBands16,
		D.shortBands16, D.shortBands16, D.shortBands8, D.shortBands8,
	}
	local TNS_MAP = D.tnsCoef

	local function makeSineWin(n)
		local w = table.create(n)
		for i = 0, n - 1 do w[i + 1] = sin(pi / n * (i + 0.5)) end
		return w
	end

	local function makeKbdWin(n, alpha)
		local half = n // 2
		local function besselI0(x)
			local sum, term, k = 1, 1, 1
			while k < 60 do
				term *= (x / (2 * k)) ^ 2
				sum += term
				if term < sum * 1e-15 then break end
				k += 1
			end
			return sum
		end
		local raw, total = table.create(half + 1), 0
		for i = 0, half do
			local t = (i - n / 4) / (n / 4)
			raw[i + 1] = besselI0(pi * alpha * sqrt(math.max(0, 1 - t * t)))
			total += raw[i + 1]
		end
		local w, acc = table.create(n), 0
		for i = 0, half - 1 do
			acc += raw[i + 1]
			local v = sqrt(acc / total)
			w[i + 1] = v
			w[n - i] = v
		end
		return w
	end

	local LONG_WIN = {[0] = makeSineWin(2048), [1] = makeKbdWin(2048, 4)}
	local SHORT_WIN = {[0] = makeSineWin(256), [1] = makeKbdWin(256, 6)}

	local function createFft(n)
		local rev = table.create(n)
		local nbits = 0
		while POW2[nbits + 1] < n do nbits += 1 end
		for i = 0, n - 1 do
			local r, x = 0, i
			for _ = 1, nbits do r = r * 2 + x % 2; x //= 2 end
			rev[i + 1] = r + 1
		end
		local twr = table.create(n // 2)
		local twi = table.create(n // 2)
		for k = 0, n // 2 - 1 do
			twr[k + 1] = cos(-2 * pi * k / n)
			twi[k + 1] = sin(-2 * pi * k / n)
		end
		return function(re, im)
			for i = 1, n do
				local j = rev[i]
				if j > i then
					re[i], re[j] = re[j], re[i]
					im[i], im[j] = im[j], im[i]
				end
			end
			local sz = 2
			while sz <= n do
				local half = sz // 2
				local step = n // sz
				for start = 1, n, sz do
					local t = 1
					for k = start, start + half - 1 do
						local wr, wi = twr[t], twi[t]
						local l = k + half
						local lr, li = re[l], im[l]
						local xr = lr * wr - li * wi
						local xi = lr * wi + li * wr
						local kr, ki = re[k], im[k]
						re[l] = kr - xr
						im[l] = ki - xi
						re[k] = kr + xr
						im[k] = ki + xi
						t += step
					end
				end
				sz *= 2
			end
		end
	end

	local function createImdct(N)
		local M = N // 2
		local h = N // 4
		local fft = createFft(h)
		local pr, pim = table.create(h), table.create(h)
		local qr, qi = table.create(h), table.create(h)
		for k = 0, h - 1 do
			pr[k + 1] = cos(-pi * (k + 0.25) / M)
			pim[k + 1] = sin(-pi * (k + 0.25) / M)
			qr[k + 1] = cos(-pi * k / M)
			qi[k + 1] = sin(-pi * k / M)
		end
		local re = table.create(h, 0)
		local im = table.create(h, 0)
		local u = table.create(M, 0)
		local scale = 2 / N
		local halfM = M // 2
		local threeHalfM = 3 * M // 2
		return function(X, base, out)
			for k = 0, h - 1 do
				local a, b = X[base + 2 * k + 1], X[base + M - 2 * k]
				local c, s = pr[k + 1], pim[k + 1]
				re[k + 1] = a * c - b * s
				im[k + 1] = a * s + b * c
			end
			fft(re, im)
			for j = 0, h - 1 do
				local c, s = qr[j + 1], qi[j + 1]
				local r, i = re[j + 1], im[j + 1]
				u[2 * j + 1] = (r * c - i * s) * scale
				u[M - 2 * j] = -(r * s + i * c) * scale
			end
			for nn = 0, halfM - 1 do out[nn + 1] = u[nn + halfM + 1] end
			for nn = halfM, threeHalfM - 1 do out[nn + 1] = -u[threeHalfM - nn] end
			for nn = threeHalfM, N - 1 do out[nn + 1] = -u[nn - threeHalfM + 1] end
		end
	end

	local imdctLong = createImdct(2048)
	local imdctShort = createImdct(256)

	local function readU32(s, p)
		return string.unpack(">I4", s, p)
	end

	local function iterateBoxes(s, from, to, fn)
		local p = from
		while p + 7 <= to do
			local size = readU32(s, p)
			local kind = string.sub(s, p + 4, p + 7)
			local header = 8
			if size == 1 then
				size = readU32(s, p + 8) * 4294967296 + readU32(s, p + 12)
				header = 16
			elseif size == 0 then
				size = to - p + 1
			end
			if size < header then return end
			if fn(kind, p, p + size - 1, p + header) == false then return end
			p += size
		end
	end

	local function locateBox(s, from, to, path, depth)
		depth = depth or 1
		local found
		iterateBoxes(s, from, to, function(kind, a, b, payload)
			if kind == path[depth] then
				found = depth == #path and {a, b, payload} or locateBox(s, payload, b, path, depth + 1)
				return found == nil
			end
			return true
		end)
		return found
	end

	local function parseInitSegment(s)
		local cfg = {objectType = 2, srIndex = 4, channels = 2}
		local stsd = locateBox(s, 1, #s, {"moov", "trak", "mdia", "minf", "stbl", "stsd"})
		if not stsd then return cfg end
		local mp4a = locateBox(s, stsd[3] + 8, stsd[2], {"mp4a"})
		if not mp4a then return cfg end
		local esds = locateBox(s, mp4a[1] + 36, mp4a[2], {"esds"})
		if not esds then return cfg end
		local p, e = esds[3] + 4, esds[2]
		local function readDescriptor()
			local tag = string.byte(s, p)
			p += 1
			local len = 0
			for _ = 1, 4 do
				local b = string.byte(s, p)
				p += 1
				len = len * 128 + b % 128
				if b < 128 then break end
			end
			return tag, len
		end
		while p <= e do
			local tag, len = readDescriptor()
			if tag == 3 then
				local flags = string.byte(s, p + 2)
				p += 3
				if flags >= 128 then p += 2 end
				if (flags // 64) % 2 == 1 then p += 1 + string.byte(s, p) end
				if (flags // 32) % 2 == 1 then p += 2 end
			elseif tag == 4 then
				p += 13
			elseif tag == 5 then
				local b0, b1 = string.byte(s, p, p + 1)
				local aot = b0 // 8
				local sri = (b0 % 8) * 2 + b1 // 128
				local ch = (b1 // 8) % 16
				if aot ~= 31 and sri ~= 15 then
					cfg.objectType = aot
					cfg.srIndex = sri
					cfg.channels = ch
				end
				break
			else
				p += len
			end
		end
		return cfg
	end

	local function extractFrames(s)
		local frames = {}
		iterateBoxes(s, 1, #s, function(kind, a, b, payload)
			if kind ~= "moof" then return true end
			local moofStart = a
			iterateBoxes(s, payload, b, function(k2, _, b2, p2)
				if k2 ~= "traf" then return true end
				local base, defaultSize = moofStart, 0
				local tfhd = locateBox(s, p2, b2, {"tfhd"})
				if tfhd then
					local q = tfhd[3]
					local flags = readU32(s, q) % 16777216
					q += 8
					if flags % 2 == 1 then
						base = readU32(s, q) * 4294967296 + readU32(s, q + 4) + 1
						q += 8
					end
					if (flags // 2) % 2 == 1 then q += 4 end
					if (flags // 8) % 2 == 1 then q += 4 end
					if (flags // 16) % 2 == 1 then defaultSize = readU32(s, q) end
				end
				iterateBoxes(s, p2, b2, function(k3, _, _, p3)
					if k3 ~= "trun" then return true end
					local fl = readU32(s, p3) % 16777216
					local count = readU32(s, p3 + 4)
					local q = p3 + 8
					local offset = 0
					if fl % 2 == 1 then
						offset = string.unpack(">i4", s, q)
						q += 4
					end
					if (fl // 4) % 2 == 1 then q += 4 end
					local pos = base + offset
					for _ = 1, count do
						local size = defaultSize
						if (fl // 256) % 2 == 1 then q += 4 end
						if (fl // 512) % 2 == 1 then
							size = readU32(s, q)
							q += 4
						end
						if (fl // 1024) % 2 == 1 then q += 4 end
						if (fl // 2048) % 2 == 1 then q += 4 end
						frames[#frames + 1] = {pos, size}
						pos += size
					end
					return true
				end)
				return true
			end)
			return true
		end)
		return frames
	end

	local function createDecoder(cfg)
		if cfg.objectType ~= 2 then
			return nil, "Unsupported AAC profile " .. tostring(cfg.objectType)
		end
		local sri = cfg.srIndex + 1
		local bandLong = LONG_BANDS[sri]
		local bandShort = SHORT_BANDS[sri]
		local nBandsLong = D.numLongBands[sri]
		local nBandsShort = D.numShortBands[sri]
		local tnsMaxL = D.tnsMaxLong[sri]
		local tnsMaxS = D.tnsMaxShort[sri]
		if not bandLong then return nil, "Unsupported sample rate" end

		local streamBuf, streamPos = nil, 0

		local function readBits(n)
			if n == 0 then return 0 end
			local byte = streamPos // 8
			local off = streamPos % 8
			local word = bufRead8(streamBuf, byte) * 16777216
				+ bufRead8(streamBuf, byte + 1) * 65536
				+ bufRead8(streamBuf, byte + 2) * 256
				+ bufRead8(streamBuf, byte + 3)
			streamPos += n
			return (word // POW2[33 - off - n]) % POW2[n + 1]
		end

		local function readBit()
			local v = (bufRead8(streamBuf, streamPos // 8) // POW2[8 - streamPos % 8]) % 2
			streamPos += 1
			return v
		end

		local function huffDecode(zero, one)
			local node = 1
			repeat
				local v = (bufRead8(streamBuf, streamPos // 8) // POW2[8 - streamPos % 8]) % 2
				streamPos += 1
				if v == 0 then node = zero[node] else node = one[node] end
			until node < 0
			return -node - 1
		end

		local function makeChannel()
			return {
				overlap = table.create(1024, 0),
				lastShape = 0, seq = 0, shape = 0,
				bandType = {}, sf = {},
				q = table.create(1024, 0),
				coef = table.create(1024, 0),
				groups = {1}, numGroups = 1, numWindows = 1,
				maxSfb = 0,
				swb = bandLong, numSwb = nBandsLong,
				tnsN = {}, tnsLen = {}, tnsOrder = {}, tnsDir = {}, tnsCoef = {},
				tnsOn = false, pulses = nil,
				z = table.create(2048, 0),
				tmp = table.create(2048, 0),
			}
		end

		local channels = {makeChannel(), makeChannel()}
		local noiseState = 0x1F2E3D4C

		local function readIcsInfo(c)
			readBits(1)
			c.seq = readBits(2)
			c.shape = readBits(1)
			local groups = c.groups
			table.clear(groups)
			groups[1] = 1
			if c.seq == 2 then
				c.maxSfb = readBits(4)
				for _ = 1, 7 do
					if readBit() == 1 then groups[#groups] += 1
					else groups[#groups + 1] = 1 end
				end
				c.numWindows = 8
				c.swb = bandShort
				c.numSwb = nBandsShort
				c.tnsMax = tnsMaxS
			else
				c.maxSfb = readBits(6)
				if readBit() == 1 then error("AAC prediction not LC") end
				c.numWindows = 1
				c.swb = bandLong
				c.numSwb = nBandsLong
				c.tnsMax = tnsMaxL
			end
			c.numGroups = #groups
		end

		local function cloneIcsInfo(src, dst)
			dst.seq = src.seq
			dst.shape = src.shape
			dst.maxSfb = src.maxSfb
			table.clear(dst.groups)
			for i, g in src.groups do dst.groups[i] = g end
			dst.numGroups = src.numGroups
			dst.numWindows = src.numWindows
			dst.swb = src.swb
			dst.numSwb = src.numSwb
			dst.tnsMax = src.tnsMax
		end

		local function decodeIcs(c, common)
			local globalGain = readBits(8)
			if not common then readIcsInfo(c) end
			local short = c.seq == 2
			local maxSfb = c.maxSfb
			local bandType = c.bandType
			local sf = c.sf
			local sectBits = short and 3 or 5
			local esc = short and 7 or 31

			for g = 0, c.numGroups - 1 do
				local k = 0
				while k < maxSfb do
					local cb = readBits(4)
					local len, incr = 0, 0
					repeat incr = readBits(sectBits); len += incr until incr ~= esc
					local stop = k + len
					if stop > maxSfb then error("bad section") end
					for sfb = k, stop - 1 do
						bandType[g * maxSfb + sfb + 1] = cb
					end
					k = stop
				end
			end

			local off0 = globalGain
			local off1 = globalGain - 90
			local off2 = 0
			local firstNoise = true
			for g = 0, c.numGroups - 1 do
				for sfb = 0, maxSfb - 1 do
					local i = g * maxSfb + sfb + 1
					local cb = bandType[i]
					if cb == 0 then
						sf[i] = 0
					elseif cb == 14 or cb == 15 then
						off2 += huffDecode(sfZero, sfOne) - 60
						sf[i] = clamp(off2, -155, 100)
					elseif cb == 13 then
						if firstNoise then
							firstNoise = false
							off1 += readBits(9) - 256
						else
							off1 += huffDecode(sfZero, sfOne) - 60
						end
						sf[i] = clamp(off1, -100, 155)
					else
						off0 += huffDecode(sfZero, sfOne) - 60
						if off0 < 0 or off0 > 255 then error("scalefactor OOB") end
						sf[i] = off0
					end
				end
			end

			c.pulses = nil
			if readBit() == 1 then
				if short then error("pulse in short window") end
				local n = readBits(2) + 1
				local pos = c.swb[readBits(6) + 1]
				local list = {}
				for _ = 1, n do
					pos += readBits(5)
					list[#list + 1] = {pos, readBits(4)}
				end
				c.pulses = list
			end

			c.tnsOn = readBit() == 1
			if c.tnsOn then
				for w = 1, c.numWindows do
					local nf = readBits(short and 1 or 2)
					c.tnsN[w] = nf
					if nf > 0 then
						local res = readBit()
						c.tnsLen[w] = c.tnsLen[w] or {}
						c.tnsOrder[w] = c.tnsOrder[w] or {}
						c.tnsDir[w] = c.tnsDir[w] or {}
						c.tnsCoef[w] = c.tnsCoef[w] or {}
						for f = 1, nf do
							c.tnsLen[w][f] = readBits(short and 4 or 6)
							local order = readBits(short and 3 or 5)
							c.tnsOrder[w][f] = order
							if order > 0 then
								c.tnsDir[w][f] = readBit()
								local compress = readBit()
								local len = res + 3 - compress
								local map = TNS_MAP[2 * compress + res + 1]
								local co = c.tnsCoef[w][f] or {}
								c.tnsCoef[w][f] = co
								for idx = 1, order do
									co[idx] = map[readBits(len) + 1]
								end
							end
						end
					end
				end
			end

			if readBit() == 1 then error("gain control not LC") end

			local q = c.q
			local swb = c.swb
			table.clear(q)
			local win = 0
			for g = 0, c.numGroups - 1 do
				local glen = c.groups[g + 1]
				for sfb = 0, maxSfb - 1 do
					local cb = bandType[g * maxSfb + sfb + 1]
					if cb >= 1 and cb <= 11 then
						local z, o, vals = cbZero[cb], cbOne[cb], cbValues[cb]
						local dim = CB_DIM[cb]
						local unsigned = CB_UNSIGNED[cb]
						local lo, hi = swb[sfb + 1], swb[sfb + 2]
						for w = 0, glen - 1 do
							local base = (win + w) * 128
							local k = lo
							while k < hi do
								local idx = huffDecode(z, o)
								if dim == 4 then
									local pp = idx * 4
									for j = 1, 4 do
										local v = vals[pp + j]
										if unsigned and v ~= 0 and readBit() == 1 then v = -v end
										q[base + k + j] = v
									end
									k += 4
								else
									local y, x = vals[idx * 2 + 1], vals[idx * 2 + 2]
									if unsigned then
										if y ~= 0 and readBit() == 1 then y = -y end
										if x ~= 0 and readBit() == 1 then x = -x end
										if cb == 11 then
											for pass = 1, 2 do
												local v = pass == 1 and y or x
												if v == 16 or v == -16 then
													local nn = 4
													while readBit() == 1 do nn += 1 end
													if nn > 12 then error("bad escape") end
													local mag = POW2[nn + 1] + readBits(nn)
													if pass == 1 then
														y = v < 0 and -mag or mag
													else
														x = v < 0 and -mag or mag
													end
												end
											end
										end
									end
									q[base + k + 1] = y
									q[base + k + 2] = x
									k += 2
								end
							end
						end
					end
				end
				win += glen
			end

			if c.pulses then
				for _, pl in c.pulses do
					local i = pl[1] + 1
					local v = q[i] or 0
					q[i] = v > 0 and v + pl[2] or v - pl[2]
				end
			end

			local coef = c.coef
			win = 0
			for w = 0, c.numWindows - 1 do
				local base = w * 128
				for k = base + swb[maxSfb + 1] + 1, base + (c.numWindows == 8 and 128 or 1024) do
					coef[k] = 0
				end
			end
			for g = 0, c.numGroups - 1 do
				local glen = c.groups[g + 1]
				for sfb = 0, maxSfb - 1 do
					local i = g * maxSfb + sfb + 1
					local cb, s = bandType[i], sf[i]
					local lo, hi = swb[sfb + 1], swb[sfb + 2]
					for w = 0, glen - 1 do
						local base = (win + w) * 128
						if cb == 0 or cb >= 14 then
							for k = base + lo + 1, base + hi do coef[k] = 0 end
						elseif cb == 13 then
							local energy = 0
							for k = base + lo + 1, base + hi do
								noiseState = (noiseState * 1664525 + 1013904223) % 4294967296
								local v = noiseState >= 2147483648 and noiseState - 4294967296 or noiseState
								coef[k] = v
								energy += v * v
							end
							local scale = 2 ^ (0.25 * s) / sqrt(energy)
							for k = base + lo + 1, base + hi do coef[k] *= scale end
						else
							local gain = GAIN_LUT[s + 1]
							for k = base + lo + 1, base + hi do
								local v = q[k] or 0
								if v == 0 then
									coef[k] = 0
								elseif v > 0 then
									coef[k] = (v < 8192 and FOURTHIRDS[v + 1] or v ^ (4 / 3)) * gain
								else
									coef[k] = -((-v) < 8192 and FOURTHIRDS[-v + 1] or (-v) ^ (4 / 3)) * gain
								end
							end
						end
					end
				end
				win += glen
			end
		end

		local function processTns(c)
			local mmm = math.min(c.tnsMax, c.maxSfb)
			if mmm == 0 then return end
			local coef, swb, lpc = c.coef, c.swb, c.tmp
			for w = 1, c.numWindows do
				local bottom = c.numSwb
				for f = 1, c.tnsN[w] or 0 do
					local top = bottom
					bottom = math.max(0, top - c.tnsLen[w][f])
					local order = c.tnsOrder[w][f]
					if order > 0 then
						local rc = c.tnsCoef[w][f]
						for i = 0, order - 1 do
							local r = -rc[i + 1]
							lpc[i + 1] = r
							for j = 0, ((i + 1) // 2) - 1 do
								local fj, bj = lpc[j + 1], lpc[i - j]
								lpc[j + 1] = fj + r * bj
								lpc[i - j] = bj + r * fj
							end
						end
						local startK = swb[math.min(bottom, mmm) + 1]
						local stopK = swb[math.min(top, mmm) + 1]
						local sz = stopK - startK
						if sz > 0 then
							local inc = 1
							if c.tnsDir[w][f] == 1 then
								inc = -1
								startK = stopK - 1
							end
							startK += (w - 1) * 128 + 1
							for m = 0, sz - 1 do
								local acc = coef[startK]
								for ii = 1, math.min(m, order) do
									acc -= coef[startK - ii * inc] * lpc[ii]
								end
								coef[startK] = acc
								startK += inc
							end
						end
					end
				end
			end
		end

		local function synthesize(c, out)
			local z, x, coef = c.z, c.tmp, c.coef
			local seq, prev, cur = c.seq, c.lastShape, c.shape
			if seq == 2 then
				for nn = 1, 2048 do z[nn] = 0 end
				for j = 0, 7 do
					imdctShort(coef, j * 128, x)
					local lw = SHORT_WIN[j == 0 and prev or cur]
					local rw = SHORT_WIN[cur]
					local o = 448 + j * 128
					for nn = 1, 128 do z[o + nn] += x[nn] * lw[nn] end
					for nn = 129, 256 do z[o + nn] += x[nn] * rw[nn] end
				end
			else
				imdctLong(coef, 0, z)
				local lw, rw = LONG_WIN[prev], LONG_WIN[cur]
				if seq == 3 then
					local sw = SHORT_WIN[prev]
					for nn = 1, 448 do z[nn] = 0 end
					for nn = 449, 576 do z[nn] *= sw[nn - 448] end
				else
					for nn = 1, 1024 do z[nn] *= lw[nn] end
				end
				if seq == 1 then
					local sw = SHORT_WIN[cur]
					for nn = 1473, 1600 do z[nn] *= sw[nn - 1472 + 128] end
					for nn = 1601, 2048 do z[nn] = 0 end
				else
					for nn = 1025, 2048 do z[nn] *= rw[nn] end
				end
			end
			local ov = c.overlap
			for nn = 1, 1024 do
				out[nn] = z[nn] + ov[nn]
				ov[nn] = z[nn + 1024]
			end
			c.lastShape = cur
		end

		local dec = {channels = cfg.channels, sampleRate = RATE_TABLE[sri]}

		function dec.decodeFrame(b, offset, outL, outR)
			streamBuf = b
			streamPos = offset * 8
			local used = 0
			while true do
				local id = readBits(3)
				if id == 7 then break end
				if id == 0 or id == 3 then
					readBits(4)
					used += 1
					local c = channels[used] or channels[1]
					decodeIcs(c, false)
					if c.tnsOn then processTns(c) end
					synthesize(c, used == 1 and outL or outR)
				elseif id == 1 then
					readBits(4)
					local a, b2 = channels[1], channels[2]
					local common = readBit() == 1
					local msPresent, ms = 0, nil
					if common then
						readIcsInfo(a)
						cloneIcsInfo(a, b2)
						msPresent = readBits(2)
						if msPresent == 1 then
							ms = {}
							for ii = 1, a.numGroups * a.maxSfb do
								ms[ii] = readBit()
							end
						end
					end
					decodeIcs(a, common)
					decodeIcs(b2, common)
					local maxSfb = b2.maxSfb
					local swb = b2.swb
					if common and msPresent > 0 then
						local win = 0
						for g = 0, a.numGroups - 1 do
							local glen = a.groups[g + 1]
							for sfb = 0, maxSfb - 1 do
								local ii = g * maxSfb + sfb + 1
								if (msPresent == 2 or ms[ii] == 1) and a.bandType[ii] < 13 and b2.bandType[ii] < 13 then
									for w = 0, glen - 1 do
										local base = (win + w) * 128
										for k = base + swb[sfb + 1] + 1, base + swb[sfb + 2] do
											local m, s = a.coef[k], b2.coef[k]
											a.coef[k] = m + s
											b2.coef[k] = m - s
										end
									end
								end
							end
							win += glen
						end
					end
					local win = 0
					for g = 0, b2.numGroups - 1 do
						local glen = b2.groups[g + 1]
						for sfb = 0, maxSfb - 1 do
							local ii = g * maxSfb + sfb + 1
							local cb = b2.bandType[ii]
							if cb == 14 or cb == 15 then
								local sign = cb == 15 and 1 or -1
								if msPresent == 1 then sign *= 1 - 2 * ms[ii]
								elseif msPresent == 2 then sign = -sign end
								local scale = sign * 2 ^ (-0.25 * b2.sf[ii])
								for w = 0, glen - 1 do
									local base = (win + w) * 128
									for k = base + swb[sfb + 1] + 1, base + swb[sfb + 2] do
										b2.coef[k] = a.coef[k] * scale
									end
								end
							end
						end
						win += glen
					end
					if a.tnsOn then processTns(a) end
					if b2.tnsOn then processTns(b2) end
					synthesize(a, outL)
					synthesize(b2, outR)
					used += 2
				elseif id == 4 then
					readBits(4)
					local align = readBit()
					local cnt = readBits(8)
					if cnt == 255 then cnt += readBits(8) end
					if align == 1 then streamPos = (streamPos + 7) // 8 * 8 end
					streamPos += cnt * 8
				elseif id == 6 then
					local cnt = readBits(4)
					if cnt == 15 then cnt += readBits(8) - 1 end
					streamPos += cnt * 8
				else
					error("unsupported element " .. id)
				end
			end
			if used == 1 then
				for nn = 1, 1024 do outR[nn] = outL[nn] end
			end
		end

		return dec
	end

	local function decodeHlsToWav(initStr, segments, progressArg)
		local onProgress, yieldFn, timeBudget
		if type(progressArg) == "function" then
			onProgress = progressArg
			yieldFn = task and task.wait or nil
			timeBudget = 0.012
		elseif type(progressArg) == "table" then
			onProgress = progressArg.onProgress
			yieldFn = progressArg.yield
			timeBudget = progressArg.budget or 0.012
		end

		local cfg = parseInitSegment(initStr)
		local dec, err = createDecoder(cfg)
		if not dec then return nil, err end

		local plans = {}
		local total = 0
		for i, seg in segments do
			local ok, fr = pcall(extractFrames, seg)
			plans[i] = ok and fr or {}
			total += #plans[i]
		end
		if total == 0 then return nil, "No audio frames found" end

		local ch = cfg.channels == 1 and 1 or 2
		local dataBytes = total * 1024 * ch * 2
		local out = bufCreate(44 + dataBytes)
		bufWriteStr(out, 0, "RIFF")
		bufWriteU32(out, 4, 36 + dataBytes)
		bufWriteStr(out, 8, "WAVEfmt ")
		bufWriteU32(out, 16, 16)
		bufWriteU16(out, 20, 1)
		bufWriteU16(out, 22, ch)
		bufWriteU32(out, 24, dec.sampleRate)
		bufWriteU32(out, 28, dec.sampleRate * ch * 2)
		bufWriteU16(out, 32, ch * 2)
		bufWriteU16(out, 34, 16)
		bufWriteStr(out, 36, "data")
		bufWriteU32(out, 40, dataBytes)

		local left = table.create(1024, 0)
		local right = table.create(1024, 0)
		local w = 44
		local done = 0
		local lastYield = os.clock()

		for i, seg in segments do
			local b = bufCreate(#seg + 8)
			bufWriteStr(b, 0, seg)
			for _, fr in plans[i] do
				if not pcall(dec.decodeFrame, b, fr[1] - 1, left, right) then
					for nn = 1, 1024 do left[nn] = 0; right[nn] = 0 end
				end
				for nn = 1, 1024 do
					local l = floor(left[nn] + 0.5)
					if l > 32767 then l = 32767 elseif l < -32768 then l = -32768 end
					bufWriteI16(out, w, l)
					w += 2
					if ch == 2 then
						local r = floor(right[nn] + 0.5)
						if r > 32767 then r = 32767 elseif r < -32768 then r = -32768 end
						bufWriteI16(out, w, r)
						w += 2
					end
				end
				done += 1
				if onProgress and done % 64 == 0 then
					pcall(onProgress, done / total)
				end
				if yieldFn and os.clock() - lastYield >= timeBudget then
					yieldFn()
					lastYield = os.clock()
				end
			end
		end

		return bufToStr(out)
	end

	return decodeHlsToWav
end

local decodeHlsToWav = buildAll()

ctx.aacDecoder = {
	hlsToWav = decodeHlsToWav,
}
