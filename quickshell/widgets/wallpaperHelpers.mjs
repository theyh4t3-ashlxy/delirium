// wallpaperHelpers.mjs — pure JS helpers for WallpaperBrowser

export function getWpKey(item) {
    if (!item) return "";
    if (item.path) return String(item.path);
    if (item.id) return "wh:" + String(item.id).toLowerCase();
    return String(item.url || item.fullUrl || "");
}

export function getBasename(p) {
    if (!p) return "";
    const idx = p.lastIndexOf("/");
    return idx >= 0 ? p.slice(idx + 1) : p;
}

export function toMediaUrl(rawUrl) {
    const u = String(rawUrl || "");
    if (!u) return "";
    if (u.startsWith("http://") || u.startsWith("https://") || u.startsWith("file://")) return u;
    return "file://" + u;
}

export function formatBytes(bytes) {
    const b = Number(bytes) || 0;
    if (b <= 0) return "";
    if (b >= 1048576) return (b / 1048576).toFixed(1) + " mb";
    return Math.round(b / 1024) + " kb";
}

export function getWallpaperTags(wpKey, customTags, normalizeTagColor) {
    if (!wpKey) return [];
    const k = String(wpKey);
    const tags = Array.isArray(customTags) ? customTags : [];
    const res = [];
    for (let i = 0; i < tags.length; i++) {
        const t = tags[i];
        if (!t || !Array.isArray(t.wallpapers)) continue;
        if (t.wallpapers.indexOf(k) !== -1) {
            res.push({
                id: t.id,
                name: t.name,
                color: normalizeTagColor ? normalizeTagColor(t.color) : String(t.color || "")
            });
        }
    }
    return res;
}

export function wpMatchesCustomTag(wpKey, tagId, customTags) {
    if (!tagId || tagId === "all") return true;
    if (!wpKey) return false;
    const tags = Array.isArray(customTags) ? customTags : [];
    const t = tags.find(x => x && x.id === tagId);
    if (!t || !Array.isArray(t.wallpapers)) return false;
    return t.wallpapers.indexOf(String(wpKey)) !== -1;
}

export function buildTagAssignTarget(item, isOnline) {
    if (!item) return null;
    const k = getWpKey(item);
    if (!k) return null;
    return {
        key: k,
        label: isOnline ? ("wallhaven #" + (item.id || "")) : (item.name || getBasename(k)),
        thumb: isOnline ? (item.thumbUrl || "") : (item.thumb || item.path || "")
    };
}

export function filterLocalLiveWallpapers(allLocalWallpapers) {
    const res = [];
    const items = allLocalWallpapers || [];
    for (let i = 0; i < items.length; i++) {
        const item = items[i];
        if (item && (item.isVideo || item.isGif || item.isLive || ["gif", "mp4", "webm", "mkv", "mov"].indexOf(item.ext) !== -1)) {
            res.push(item);
        }
    }
    return res;
}

export function buildLocalFilenameSet(allLocalWallpapers) {
    const map = {};
    const items = allLocalWallpapers || [];
    for (let i = 0; i < items.length; i++) {
        const p = items[i]?.path || "";
        if (!p) continue;
        const slash = p.lastIndexOf("/");
        const fname = (slash >= 0 ? p.slice(slash + 1) : p).toLowerCase();
        if (fname) map[fname] = true;
        // also index wallhaven id if file starts with wallhaven-<id>
        const m = fname.match(/wallhaven-([a-z0-9]+)/);
        if (m && m[1]) map[m[1]] = true;
    }
    return map;
}

export function hasLocalWallpaper(localFilenameSet, idOrUrl) {
    if (!idOrUrl || !localFilenameSet) return false;
    const low = String(idOrUrl).toLowerCase();
    if (localFilenameSet[low]) return true;
    const m = low.match(/wallhaven-([a-z0-9]+)/);
    return Boolean(m && m[1] && localFilenameSet[m[1]]);
}

export function getUniqueParentCategories(allLocalWallpapers) {
    const cats = ["all"];
    const items = allLocalWallpapers || [];
    for (let i = 0; i < items.length; i++) {
        const pCat = items[i]?.parentCategory || "root";
        if (pCat && cats.indexOf(pCat) === -1) cats.push(pCat);
    }
    return cats;
}

export function getUniqueSubCategories(allLocalWallpapers, parentCategory) {
    if (!parentCategory || parentCategory === "all") return [];
    const subs = ["all"];
    const items = allLocalWallpapers || [];
    for (let i = 0; i < items.length; i++) {
        const item = items[i];
        if (item && item.parentCategory === parentCategory && item.subCategory && item.subCategory !== "") {
            if (subs.indexOf(item.subCategory) === -1) subs.push(item.subCategory);
        }
    }
    return subs.length > 1 ? subs : [];
}

export function filterAndSortLocalWallpapers(allLocalWallpapers, opts) {
    const result = [];
    const items = allLocalWallpapers || [];
    const pFilter = opts?.parentCategory || "all";
    const subFilter = opts?.subCategory || "all";
    const mFilter = opts?.mediaFilter || "all";
    const tFilter = opts?.tagFilter || "all";
    const sQuery = String(opts?.searchQuery || "").trim().toLowerCase();
    const sortMode = opts?.sortMode || "name";
    const customTags = opts?.customTags || [];

    for (let i = 0; i < items.length; i++) {
        const item = items[i];
        if (!item) continue;
        const catStr = (item.category ?? "").toLowerCase();
        const nameStr = (item.name ?? "").toLowerCase();
        const pCat = item.parentCategory ?? "";
        const subCat = item.subCategory ?? "";
        const pMatch = pFilter === "all" || pCat === pFilter || catStr.indexOf(pFilter.toLowerCase()) !== -1;
        const subMatch = subFilter === "all" || subCat === subFilter;
        const isVid = Boolean(item.isVideo);
        const isGif = Boolean(item.isGif);
        const mMatch = mFilter === "all"
            || (mFilter === "video" && isVid)
            || (mFilter === "gif" && isGif)
            || (mFilter === "images" && !isVid && !isGif);
        const tMatch = wpMatchesCustomTag(getWpKey(item), tFilter, customTags);
        const searchMatch = sQuery === "" || nameStr.indexOf(sQuery) !== -1 || catStr.indexOf(sQuery) !== -1;

        if (pMatch && subMatch && mMatch && tMatch && searchMatch) result.push(item);
    }

    if (sortMode === "name") {
        result.sort((a, b) => (a.name || "").localeCompare(b.name || ""));
    } else if (sortMode === "category") {
        result.sort((a, b) => (a.category || "").localeCompare(b.category || "") || (a.name || "").localeCompare(b.name || ""));
    }
    return result;
}

export function buildWallhavenConfText(opts, escapeField) {
    const lines = [
        "# Quickshell Wallhaven preferences & optional API key",
        "sorting=" + escapeField(opts.sorting),
        "order=" + escapeField(opts.order),
        "topRange=" + escapeField(opts.topRange),
        "categories=" + escapeField(opts.categories),
        "purity=" + escapeField(opts.purity),
        "ratios=" + escapeField(opts.ratios),
        "atleast=" + escapeField(opts.atleast),
        "color=" + escapeField(opts.color),
        "resolution=" + escapeField(opts.resolution),
        "apiKey=" + escapeField(opts.apiKey)
    ];
    return lines.join("\n") + "\n";
}

export function parseFavRecords(recs) {
    const list = [];
    for (let i = 0; i < (recs || []).length; i++) {
        const r = recs[i];
        if (!r || !r.id) continue;
        list.push({
            id: r.id,
            fullUrl: r.fullUrl || "",
            thumbUrl: r.thumbUrl || "",
            resolution: r.resolution || "",
            fileType: r.fileType || "jpg",
            colors: r.colors ? r.colors.split("|").filter(Boolean) : []
        });
    }
    return list;
}

export function serializeFavRows(favs) {
    const rows = [];
    for (let i = 0; i < (favs || []).length; i++) {
        const it = favs[i];
        if (!it || !it.id) continue;
        rows.push({
            id: it.id,
            fullUrl: it.fullUrl || "",
            thumbUrl: it.thumbUrl || "",
            resolution: it.resolution || "",
            fileType: it.fileType || "jpg",
            colors: Array.isArray(it.colors) ? it.colors.join("|") : ""
        });
    }
    return rows;
}

export function isFavWallhaven(favs, wpId) {
    if (!wpId || !favs) return false;
    const target = String(wpId).toLowerCase();
    for (let i = 0; i < favs.length; i++) {
        if (String(favs[i]?.id || "").toLowerCase() === target) return true;
    }
    return false;
}

export function toggleFavWallhavenList(favs, item) {
    if (!item || !item.id) return favs || [];
    const target = String(item.id).toLowerCase();
    const curList = favs || [];
    const next = [];
    let existed = false;
    for (let i = 0; i < curList.length; i++) {
        const cur = curList[i];
        if (String(cur?.id || "").toLowerCase() === target) {
            existed = true;
        } else {
            next.push(cur);
        }
    }
    if (!existed) {
        next.unshift({
            id: target,
            fullUrl: item.fullUrl || "",
            thumbUrl: item.thumbUrl || "",
            resolution: item.resolution || "",
            fileType: item.fileType || "jpg",
            colors: Array.isArray(item.colors) ? item.colors : []
        });
    }
    return next;
}

// lightweight regex scraper for wallhaven API v1 search responses (zero JSON.parse)
export function parseWallhavenResponse(raw) {
    if (!raw) return { items: [], lastPage: 1, total: 0 };
    const metaIdx = raw.lastIndexOf('"meta"');
    const dataRaw = metaIdx > 0 ? raw.slice(0, metaIdx) : raw;
    const metaRaw = metaIdx > 0 ? raw.slice(metaIdx) : "";
    const lastPageMatch = metaRaw.match(/"last_page"\s*:\s*(\d+)/);
    const totalMatch = metaRaw.match(/"total"\s*:\s*(\d+)/);

    const results = [];
    const blocks = dataRaw.split('"id":');
    for (let i = 1; i < blocks.length; i++) {
        const b = blocks[i];
        const idMatch = b.match(/^\s*"([^"]+)"/);
        const pathMatch = b.match(/"path"\s*:\s*"([^"]+)"/);
        const thumbLarge = b.match(/"large"\s*:\s*"([^"]+)"/);
        const thumbSmall = b.match(/"small"\s*:\s*"([^"]+)"/);
        const resMatch = b.match(/"resolution"\s*:\s*"([^"]+)"/);
        const ratioMatch = b.match(/"ratio"\s*:\s*"([^"]+)"/);
        const typeMatch = b.match(/"file_type"\s*:\s*"image\/([^"]+)"/);
        const colorsMatch = b.match(/"colors"\s*:\s*\[([^\]]*)\]/);
        const colorsList = [];
        if (colorsMatch && colorsMatch[1]) {
            const hexMatches = colorsMatch[1].match(/#[0-9a-fA-F]{6}/g) || [];
            for (let c = 0; c < hexMatches.length; c++) colorsList.push(hexMatches[c].toLowerCase());
        }
        if (pathMatch) {
            const fullUrl = pathMatch[1].replace(/\\\//g, "/");
            const thumbUrl = thumbLarge
                ? thumbLarge[1].replace(/\\\//g, "/")
                : (thumbSmall ? thumbSmall[1].replace(/\\\//g, "/") : fullUrl);
            results.push({
                id: idMatch ? idMatch[1].toLowerCase() : "",
                fullUrl: fullUrl,
                thumbUrl: thumbUrl,
                resolution: resMatch ? resMatch[1] : "",
                ratio: ratioMatch ? ratioMatch[1] : "",
                fileType: typeMatch ? typeMatch[1].toLowerCase() : "img",
                colors: colorsList
            });
        }
    }
    return {
        items: results,
        lastPage: lastPageMatch ? Math.max(1, parseInt(lastPageMatch[1], 10) || 1) : 1,
        total: totalMatch ? (parseInt(totalMatch[1], 10) || results.length) : results.length
    };
}

export function parseWallhavenDetail(raw) {
    if (!raw) return null;
    const uploaderM = raw.match(/"uploader"\s*:\s*\{[^}]*"username"\s*:\s*"([^"]+)"/);
    const viewsM = raw.match(/"views"\s*:\s*(\d+)/);
    const favsM = raw.match(/"favorites"\s*:\s*(\d+)/);
    const sizeM = raw.match(/"file_size"\s*:\s*(\d+)/);
    const purityM = raw.match(/"purity"\s*:\s*"([^"]+)"/);
    const catM = raw.match(/"category"\s*:\s*"([^"]+)"/);
    const ratioM = raw.match(/"ratio"\s*:\s*"([^"]+)"/);
    const colorsM = raw.match(/"colors"\s*:\s*\[([^\]]*)\]/);
    const colorsList = [];
    if (colorsM && colorsM[1]) {
        const hexes = colorsM[1].match(/#[0-9a-fA-F]{6}/g) || [];
        for (let i = 0; i < hexes.length; i++) colorsList.push(hexes[i].toLowerCase());
    }
    const tagsList = [];
    const tagsIdx = raw.indexOf('"tags"');
    if (tagsIdx >= 0) {
        const tagsSlice = raw.slice(tagsIdx);
        const nameRegex = /"name"\s*:\s*"([^"]+)"/g;
        let m;
        while ((m = nameRegex.exec(tagsSlice)) !== null && tagsList.length < 18) {
            const tagVal = m[1].replace(/\\\//g, "/").toLowerCase();
            if (tagsList.indexOf(tagVal) === -1) tagsList.push(tagVal);
        }
    }
    return {
        loaded: true,
        loading: false,
        error: "",
        uploader: uploaderM ? uploaderM[1] : "anon",
        fileSize: sizeM ? formatBytes(sizeM[1]) : "",
        purity: purityM ? purityM[1].toLowerCase() : "sfw",
        category: catM ? catM[1].toLowerCase() : "general",
        views: viewsM ? (parseInt(viewsM[1], 10) || 0) : 0,
        favorites: favsM ? (parseInt(favsM[1], 10) || 0) : 0,
        ratio: ratioM ? ratioM[1] : "",
        colors: colorsList,
        tags: tagsList
    };
}

export function buildLocalDetailState(item) {
    if (!item) return null;
    const pathStr = item.path || item.url || "";
    if (!pathStr) return null;
    const thumb = toMediaUrl(item.thumb || pathStr);
    const previewUrl = toMediaUrl(pathStr);
    const typeStr = item.isVideo ? "video" : (item.isGif ? "gif" : (item.ext || "image"));
    return {
        selectedDetailItem: {
            isLocal: true,
            id: item.name || getBasename(pathStr) || "wallpaper",
            path: pathStr,
            thumbUrl: item.isVideo ? thumb : previewUrl,
            fullUrl: previewUrl,
            resolution: typeStr,
            category: item.category || "root",
            rawItem: item
        },
        detailMeta: {
            loaded: true,
            loading: false,
            error: "",
            uploader: "",
            fileSize: "",
            purity: "",
            category: (item.category && item.category !== "root") ? item.category : "local library",
            views: 0,
            favorites: 0,
            ratio: "",
            colors: [],
            tags: []
        }
    };
}

export function buildInitialOnlineDetailMeta(item) {
    return {
        loaded: false,
        loading: true,
        error: "",
        uploader: "",
        fileSize: "",
        purity: "",
        category: "",
        views: 0,
        favorites: 0,
        ratio: item?.ratio || "",
        colors: Array.isArray(item?.colors) ? item.colors : [],
        tags: []
    };
}

export function normalizeResolution(res) {
    return String(res || "").trim().replace(/\s*[\*xX]\s*/g, "x").replace(/\s+/g, "");
}

export function buildWallhavenSearchUrl(opts) {
    const params = [];
    if (opts.query !== "") params.push("q=" + encodeURIComponent(opts.query));
    params.push("sorting=" + encodeURIComponent(opts.sorting));
    params.push("order=" + encodeURIComponent(opts.order || "desc"));
    if (opts.sorting === "toplist") params.push("topRange=" + encodeURIComponent(opts.topRange || "1M"));
    params.push("page=" + opts.page);
    params.push("categories=" + encodeURIComponent(opts.categories || "111"));
    params.push("purity=" + encodeURIComponent(opts.purity || "100"));

    if (opts.resolution !== "" && opts.resolution.toLowerCase() !== "any") {
        params.push("resolutions=" + encodeURIComponent(opts.resolution));
    }
    if (opts.atleast !== "") params.push("atleast=" + encodeURIComponent(opts.atleast));
    if (opts.ratios !== "") params.push("ratios=" + encodeURIComponent(opts.ratios));
    if (opts.color !== "") params.push("colors=" + encodeURIComponent(opts.color));

    return "https://wallhaven.cc/api/v1/search?" + params.join("&");
}

export function emptyDetailMeta() {
    return { loaded: false, loading: false, error: "", uploader: "", fileSize: "", purity: "", category: "", views: 0, favorites: 0, ratio: "", colors: [], tags: [] };
}
