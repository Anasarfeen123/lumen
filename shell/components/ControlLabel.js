.pragma library

// Settings controls can sit in a Row inside SetRow's slot. Follow that
// visual label without relying on a fixed number of parent containers.
function fromRow(item, key, fallback) {
    for (let p = item.parent; p; p = p.parent) {
        if (typeof p.title === "string" && p.title && typeof p.description === "string")
            return p[key] || fallback;
    }
    return fallback;
}
