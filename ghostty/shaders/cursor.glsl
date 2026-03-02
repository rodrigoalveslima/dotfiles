// Cursor trail shader for Ghostty terminal.
// Based on https://github.com/vossenwout/pookie-dotfiles/tree/main/ghostty/.config/ghostty

// === Configuration ===========================================================

const vec4 TRAIL_COLOR = vec4(0.902, 0.765, 0.518, 0.7);        // #E6C384 carpYellow
const vec4 TRAIL_COLOR_ACCENT = vec4(1.0, 0.627, 0.4, 0.6);     // #FFA066 surimiOrange
const float DURATION = 0.35;
// Minimum distance (as a multiple of cursor size) before a trail is drawn.
// Prevents trails from appearing during normal typing.
const float DRAW_THRESHOLD = 1.5;
// When true, suppresses trails for same-line cursor jumps (e.g., word navigation).
const bool HIDE_TRAILS_ON_SAME_LINE = false;

// === SDF Primitives ==========================================================

// Exponential decay easing: fast start, slow finish (used to fade the trail over time).
float ease(float x) {
    return pow(1.0 - x, 10.0);
}

// Signed distance from point `p` to an axis-aligned rectangle centered at `center` with half-extents `halfSize`.
float sdfRectangle(in vec2 p, in vec2 center, in vec2 halfSize) {
    vec2 d = abs(p - center) - halfSize;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Evaluates one edge (a -> b) of a polygon for the winding-number SDF technique.
// Updates the running squared distance `d` and flips the sign `s` when the edge crosses the query point.
// Branchless: uses step() instead of conditionals to avoid GPU divergence.
float sdfEdge(in vec2 p, in vec2 a, in vec2 b, inout float sign, float d) {
    vec2 edge = b - a;
    vec2 toPoint = p - a;

    // Closest point on the edge segment to p
    vec2 proj = a + edge * clamp(dot(toPoint, edge) / dot(edge, edge), 0.0, 1.0);
    d = min(d, dot(p - proj, p - proj));

    // Winding number: flip sign when the edge crosses the horizontal ray from p
    float aboveA = step(0.0, p.y - a.y);
    float belowB = 1.0 - step(0.0, p.y - b.y);
    float leftOfEdge = 1.0 - step(0.0, edge.x * toPoint.y - edge.y * toPoint.x);
    float allTrue = aboveA * belowB * leftOfEdge;
    float allFalse = (1.0 - aboveA) * (1.0 - belowB) * (1.0 - leftOfEdge);
    sign *= mix(1.0, -1.0, step(0.5, allTrue + allFalse));

    return d;
}

// Signed distance from point `p` to a parallelogram defined by four vertices (wound counter-clockwise).
float sdfParallelogram(in vec2 p, in vec2 v0, in vec2 v1, in vec2 v2, in vec2 v3) {
    float sign = 1.0;
    float d = dot(p - v0, p - v0);

    d = sdfEdge(p, v0, v3, sign, d);
    d = sdfEdge(p, v1, v0, sign, d);
    d = sdfEdge(p, v2, v1, sign, d);
    d = sdfEdge(p, v3, v2, sign, d);

    return sign * sqrt(d);
}

// === Coordinate & Animation Helpers ==========================================

// Converts pixel coordinates to normalized space (centered, aspect-correct).
// When `isPosition` is 1.0, centers the origin; when 0.0, only scales (for sizes).
vec2 toNormalized(vec2 value, float isPosition) {
    return (value * 2.0 - (iResolution.xy * isPosition)) / iResolution.y;
}

// S-curve interpolation for smooth animation progress.
float sCurve(float t) {
    float sqr = t * t;
    return sqr / (2.0 * (sqr - t) + 1.0);
}

// Converts an SDF distance to a soft alpha mask (1.0 inside, 0.0 outside) for smooth edges.
float antialiasing(float dist) {
    return 1.0 - smoothstep(0.0, 4.0 / iResolution.y, dist);
}

// Returns 1.0 when the cursor moved within the same quadrant (same-sign deltas),
// 0.0 when it moved diagonally across quadrants (opposite-sign deltas).
// Used to pick which corner of the cursor anchors the trail parallelogram.
float anchorFactor(vec2 current, vec2 previous) {
    return step(0.0, (current.x - previous.x) * (current.y - previous.y));
}

// Center of a cursor rect packed as vec4(x, y, width, height).
vec2 cursorCenter(vec4 cursor) {
    return cursor.xy + cursor.zw * vec2(0.5, -0.5);
}

// === Entry Point =============================================================

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    #if !defined(WEB)
    fragColor = texture(iChannel0, fragCoord.xy / iResolution.xy);
    #endif

    vec2 uv = toNormalized(fragCoord, 1.0);

    // Normalize cursor positions (xy) and sizes (zw) to screen space
    vec4 currentCursor = vec4(toNormalized(iCurrentCursor.xy, 1.0), toNormalized(iCurrentCursor.zw, 0.0));
    vec4 previousCursor = vec4(toNormalized(iPreviousCursor.xy, 1.0), toNormalized(iPreviousCursor.zw, 0.0));

    // Skip trail if cursor hasn't moved far enough
    vec2 currentCenter = cursorCenter(currentCursor);
    vec2 previousCenter = cursorCenter(previousCursor);
    float cursorSize = max(currentCursor.z, currentCursor.w);
    float trailLength = distance(currentCenter, previousCenter);
    bool isFarEnough = trailLength > DRAW_THRESHOLD * cursorSize;
    bool isOnSeparateLine = HIDE_TRAILS_ON_SAME_LINE ? currentCursor.y != previousCursor.y : true;

    if (isFarEnough && isOnSeparateLine) {
        // Pick which corner anchors the trail based on movement direction
        float anchor = anchorFactor(currentCursor.xy, previousCursor.xy);
        float inverseAnchor = 1.0 - anchor;

        // Build parallelogram connecting current and previous cursor positions
        vec2 v0 = vec2(currentCursor.x + currentCursor.z * anchor, currentCursor.y - currentCursor.w);
        vec2 v1 = vec2(currentCursor.x + currentCursor.z * inverseAnchor, currentCursor.y);
        vec2 v2 = vec2(previousCursor.x + currentCursor.z * inverseAnchor, previousCursor.y);
        vec2 v3 = vec2(previousCursor.x + currentCursor.z * anchor, previousCursor.y - previousCursor.w);

        // Animate: fade trail from previous cursor toward current cursor over time
        float progress = ease(sCurve(clamp((iTime - iTimeCursorChange) / DURATION, 0.0, 1.0)));
        float distToCurrentCursor = distance(uv, currentCenter);
        float fadeAlpha = min(distToCurrentCursor / (trailLength * progress), 1.0);

        // Compute signed distances for cursor rectangle and trail parallelogram
        float sdfCursor = sdfRectangle(uv, currentCursor.xy - currentCursor.zw * vec2(-0.5, 0.5), currentCursor.zw * 0.5);
        float sdfTrail = sdfParallelogram(uv, v0, v1, v2, v3);

        // Composite: accent glow inside trail, main color at edges, fade by distance, mask out cursor
        vec4 trailColor = vec4(fragColor);
        trailColor = mix(trailColor, TRAIL_COLOR_ACCENT, 1.0 - smoothstep(sdfTrail, -0.01, 0.001));
        trailColor = mix(trailColor, TRAIL_COLOR, antialiasing(sdfTrail));
        trailColor = mix(fragColor, trailColor, 1.0 - fadeAlpha);
        fragColor = mix(trailColor, fragColor, step(sdfCursor, 0.0));
    }
}
