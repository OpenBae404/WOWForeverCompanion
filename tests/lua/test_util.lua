local ns, T = ...
local U = ns.Util

T.eq(U.Band(0), 0, "band of level 0")
T.eq(U.Band(29), 20, "band of level 29")
T.eq(U.Band(60), 60, "band of level 60")
T.eq(U.Band(99), 60, "band clamps at the level cap")

T.eq(U.UsableByClass(-1, 11), true, "classMask -1 means any class")
T.eq(U.UsableByClass(0, 11), true, "classMask 0 means any class")
T.eq(U.UsableByClass(1024, 11), true, "druid bit is 1024")
T.eq(U.UsableByClass(1, 11), false, "a warrior-only item is not usable by a druid")
T.eq(U.UsableByClass(1, 1), true, "a warrior-only item is usable by a warrior")

T.eq(U.Money(123456), "12g 34s 56c", "money formats as g/s/c")
T.eq(U.Round(1.2345, 2), 1.23, "rounding to 2 places")
