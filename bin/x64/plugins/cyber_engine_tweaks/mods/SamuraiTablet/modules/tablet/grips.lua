-- THE GRIPS (2026-12-22): how the hand holds the tablet, picked in Mod Settings ("Grip style",
-- ModSettings.reds). Each is a finger pose AND the tablet's place in the hand.
--
--   flat    the left edge: the thumb on the front, straight fingers behind
--   curled  the forearm behind the tablet, the fingers hooked over its right edge
--   loose   the left edge near the bottom corner, the fingers relaxed
--           (0, the default since the user tried all four, 2026-12-22)
-- (A fourth, "legacy", was the place set in the Tablet Positioner, a CET window. Both went on
-- 2026-12-23, the user: a way to make your own grip may come back later.)
--
-- WHERE THEY COME FROM. The game's own people holding a tablet (basegame_4_animation.archive,
-- *lh_tablet*.anims, the clip named above each): their finger bones are the same as V's. They hold
-- tablet_c_neo_military.mesh, and ours (tablet_large.mesh) is that mesh 1.39 times bigger: the
-- place below keeps the edge they hold, the height they hold it at and the glass's middle depth, and
-- lets the rest of ours reach further. Two of them hold it upright; ours stays landscape.
-- Worked out by C:\wkr\tabpose\simdgrip2.ps1; tried in game 2026-12-22: all three
-- hold well as worked out, no nudging needed.
--
-- place: the tablet entity's own transform on the LeftHand bone (carrier.lua; mirrored there for
-- the right hand). The entity's origin is the glass's middle. fingers: parent-local, under the left
-- hand's bone names (grip.lua).
local G={}
G.names={[0]='loose','flat','curled'}   -- the setting's numbers (ModSettings.reds SamuraiTabletGrip)
function G.name(number)return G.names[number] or 'loose'end

G.grips={
    -- corpo__stand__lh_tablet__01, 1.0 s
    flat = {
        place = { pos = { 0.210316, 0.075920, -0.095969 }, rot = { i = -0.734101, j = -0.135763, k = 0.357262, r = 0.561273 } },
        fingers = {
            { 'LeftInHandThumb', -0.952749, 0.229019, 0.195196, 0.041458 },
            { 'LeftInHandIndex', -0.753225, 0.049571, 0.027544, -0.655314 },
            { 'LeftInHandMiddle', 0.687999, 0.014766, 0.046943, 0.724041 },
            { 'LeftInHandRing', 0.652841, 0.076988, 0.088840, 0.748318 },
            { 'LeftInHandPinky', 0.571069, 0.098824, 0.171470, 0.796688 },
            { 'LeftHandThumb1', -0.000021, -0.000021, -0.381055, 0.924552 },
            { 'LeftHandThumb2', -0.000022, -0.000022, -0.004424, 0.999990 },
            { 'LeftHandIndex1', -0.132978, 0.088115, -0.093701, 0.982737 },
            { 'LeftHandIndex2', -0.000022, -0.000022, -0.137801, 0.990460 },
            { 'LeftHandIndex3', -0.000299, -0.001158, 0.001647, 0.999998 },
            { 'LeftHandMiddle1', -0.020299, 0.004800, -0.138650, 0.990122 },
            { 'LeftHandMiddle2', -0.000021, -0.000021, -0.209381, 0.977834 },
            { 'LeftHandMiddle3', -0.000194, -0.000583, -0.036226, 0.999343 },
            { 'LeftHandRing1', -0.031460, -0.051858, -0.051211, 0.996844 },
            { 'LeftHandRing2', 0.000000, 0.000000, -0.486268, 0.873810 },
            { 'LeftHandRing3', 0.001381, -0.009785, 0.080462, 0.996709 },
            { 'LeftHandPinky1', -0.007785, -0.040896, -0.217391, 0.975196 },
            { 'LeftHandPinky2', 0.000000, 0.000000, -0.396799, 0.917906 },
            { 'LeftHandPinky3', -0.000022, 0.000453, 0.092541, 0.995709 },
        },
    },
    -- stand__lh_tablet__02, 1.0 s
    curled = {
        place = { pos = { -0.079604, -0.033874, -0.072162 }, rot = { i = -0.652536, j = -0.118102, k = -0.035563, r = 0.747653 } },
        fingers = {
            { 'LeftInHandThumb', -0.936129, 0.337474, 0.042401, -0.089307 },
            { 'LeftInHandIndex', -0.753225, 0.048887, 0.028231, -0.655336 },
            { 'LeftInHandMiddle', 0.688065, 0.015532, 0.046370, 0.723999 },
            { 'LeftInHandRing', 0.653737, 0.070632, 0.096389, 0.747227 },
            { 'LeftInHandPinky', 0.569285, 0.101202, 0.240436, 0.779656 },
            { 'LeftHandThumb1', 0.004790, 0.042006, -0.121509, 0.991690 },
            { 'LeftHandThumb2', 0.000000, 0.000000, -0.230900, 0.972978 },
            { 'LeftHandIndex1', -0.033797, 0.052774, -0.241046, 0.968488 },
            { 'LeftHandIndex2', 0.000000, 0.000000, -0.561196, 0.827683 },
            { 'LeftHandIndex3', 0.000000, 0.000000, -0.551427, 0.834223 },
            { 'LeftHandMiddle1', 0.045216, 0.025337, -0.220253, 0.974065 },
            { 'LeftHandMiddle2', 0.000000, 0.000000, -0.617397, 0.786652 },
            { 'LeftHandMiddle3', -0.000122, 0.000122, -0.537629, 0.843181 },
            { 'LeftHandRing1', 0.045734, -0.079862, -0.168330, 0.981425 },
            { 'LeftHandRing2', 0.000000, 0.000000, -0.561789, 0.827281 },
            { 'LeftHandRing3', 0.000000, 0.000000, -0.608532, 0.793529 },
            { 'LeftHandPinky1', 0.138970, -0.158466, -0.212140, 0.954239 },
            { 'LeftHandPinky2', 0.000000, 0.000000, -0.374171, 0.927360 },
            { 'LeftHandPinky3', 0.000000, 0.000000, -0.525777, 0.850623 },
        },
    },
    -- sit_table__lh_tablet__01, 1.0 s
    loose = {
        place = { pos = { 0.188993, -0.034052, -0.183884 }, rot = { i = -0.801701, j = 0.145478, k = 0.505755, r = 0.283414 } },
        fingers = {
            { 'LeftInHandThumb', -0.968062, 0.219746, 0.102373, 0.063928 },
            { 'LeftInHandIndex', -0.750916, 0.023053, 0.016080, -0.659799 },
            { 'LeftInHandMiddle', 0.687892, 0.014887, 0.046956, 0.724139 },
            { 'LeftInHandRing', 0.631391, 0.103055, 0.059990, 0.766242 },
            { 'LeftInHandPinky', 0.517448, 0.186071, 0.118655, 0.826769 },
            { 'LeftHandThumb1', 0.043452, -0.065553, -0.074418, 0.994121 },
            { 'LeftHandThumb2', 0.000000, 0.000000, -0.107579, 0.994197 },
            { 'LeftHandIndex1', -0.061197, -0.018130, -0.167047, 0.983881 },
            { 'LeftHandIndex2', 0.000000, 0.000000, -0.362725, 0.931896 },
            { 'LeftHandIndex3', 0.000000, 0.000000, -0.248275, 0.968689 },
            { 'LeftHandMiddle1', 0.015582, -0.002160, -0.438171, 0.898754 },
            { 'LeftHandMiddle2', 0.000000, 0.000000, -0.293624, 0.955921 },
            { 'LeftHandMiddle3', 0.000000, 0.000000, -0.126092, 0.992019 },
            { 'LeftHandRing1', 0.020886, 0.006383, -0.449416, 0.893056 },
            { 'LeftHandRing2', 0.000000, 0.000000, -0.368635, 0.929574 },
            { 'LeftHandRing3', 0.000532, -0.000122, -0.153909, 0.988085 },
            { 'LeftHandPinky1', 0.063698, 0.024351, -0.422729, 0.903687 },
            { 'LeftHandPinky2', 0.000000, 0.000000, -0.434604, 0.900622 },
            { 'LeftHandPinky3', 0.001184, 0.000423, -0.176132, 0.984366 },
        },
    },
}
return G
