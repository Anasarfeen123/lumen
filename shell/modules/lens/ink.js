.pragma library
// The shapes ink can take: each is a list of polylines (a list of [x, y])
function line(a, b) { return [[[a.x, a.y], [b.x, b.y]]]; }

// Shift: straight up, across, or at 45°; a square, a circle
function snapLine(a, b) {
    const len = Math.hypot(b.x - a.x, b.y - a.y), step = Math.PI / 4;
    const at = Math.round(Math.atan2(b.y - a.y, b.x - a.x) / step) * step;
    return { x: a.x + len * Math.cos(at), y: a.y + len * Math.sin(at) };
}
function snapBox(a, b) {
    const d = Math.max(Math.abs(b.x - a.x), Math.abs(b.y - a.y));
    return { x: a.x + (b.x < a.x ? -d : d), y: a.y + (b.y < a.y ? -d : d) };
}

function arrow(a, b, width) {
    const at = Math.atan2(b.y - a.y, b.x - a.x), len = Math.hypot(b.x - a.x, b.y - a.y);
    const head = Math.min(len * 0.45, 12 + width * 2.6), open = 0.5;
    const wing = s => [b.x - head * Math.cos(at + s * open), b.y - head * Math.sin(at + s * open)];
    return [[[a.x, a.y], [b.x, b.y]], [wing(1), [b.x, b.y], wing(-1)]];
}
function box(a, b) { return [[[a.x, a.y], [b.x, a.y], [b.x, b.y], [a.x, b.y], [a.x, a.y]]]; }
function oval(a, b) {
    const cx = (a.x + b.x) / 2, cy = (a.y + b.y) / 2, rx = Math.abs(b.x - a.x) / 2, ry = Math.abs(b.y - a.y) / 2, out = [];
    for (let i = 0; i <= 64; i++) out.push([cx + rx * Math.cos(i * Math.PI / 32), cy + ry * Math.sin(i * Math.PI / 32)]);
    return [out];
}
function shape(tool, a, b, width, straight) {
    if (tool === "line" || tool === "arrow") { const e = straight ? snapLine(a, b) : b; return tool === "line" ? line(a, e) : arrow(a, e, width); }
    const e = straight ? snapBox(a, b) : b;
    return tool === "box" ? box(a, e) : oval(a, e);
}

// A hand-drawn line, evened out: each point leans on its neighbours
function smooth(points) {
    if (points.length < 4) return points;
    let p = points;
    for (let round = 0; round < 2; round++) {
        const q = [p[0]];
        for (let i = 1; i < p.length - 1; i++) q.push([(p[i - 1][0] + 2 * p[i][0] + p[i + 1][0]) / 4, (p[i - 1][1] + 2 * p[i][1] + p[i + 1][1]) / 4]);
        q.push(p[p.length - 1]);
        p = q;
    }
    return p;
}

// What a held pen meant: a straight line, a circle, a box, or null
function guess(points) {
    if (points.length < 6) return null;
    const a = points[0], b = points[points.length - 1];
    let len = 0, x0 = a[0], x1 = a[0], y0 = a[1], y1 = a[1];
    for (let i = 1; i < points.length; i++) {
        len += Math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]);
        x0 = Math.min(x0, points[i][0]); x1 = Math.max(x1, points[i][0]); y0 = Math.min(y0, points[i][1]); y1 = Math.max(y1, points[i][1]);
    }
    const gap = Math.hypot(b[0] - a[0], b[1] - a[1]);
    if (len < 40) return null;
    if (gap / len > 0.93) return { tool: "line", a: { x: a[0], y: a[1] }, b: { x: b[0], y: b[1] } };
    const w = x1 - x0, h = y1 - y0;
    if (gap > Math.max(w, h) * 0.3 || w < 24 || h < 24) return null;
    // how far each point lies from the oval and from the box that fit it
    let oval = 0, box = 0;
    const cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
    for (const p of points) {
        oval += Math.abs(Math.hypot((p[0] - cx) / (w / 2), (p[1] - cy) / (h / 2)) - 1);
        box += Math.min((p[0] - x0) / w, (x1 - p[0]) / w, (p[1] - y0) / h, (y1 - p[1]) / h) * 2;
    }
    oval /= points.length; box /= points.length;
    if (Math.min(oval, box) > 0.17) return null;
    return { tool: oval <= box ? "oval" : "box", a: { x: x0, y: y0 }, b: { x: x1, y: y1 } };
}

// Does a stroke pass within r of a point? (between its points too)
function touches(lines, x, y, r) {
    for (const l of lines) for (let i = 0; i < l.length; i++) {
        const p = l[i], q = l[Math.min(i + 1, l.length - 1)], dx = q[0] - p[0], dy = q[1] - p[1], d2 = dx * dx + dy * dy;
        const t = d2 ? Math.max(0, Math.min(1, ((x - p[0]) * dx + (y - p[1]) * dy) / d2)) : 0;
        if (Math.hypot(p[0] + t * dx - x, p[1] + t * dy - y) < r) return true;
    }
    return false;
}
