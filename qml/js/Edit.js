/*
 * Copyright (C) 2026 Herman van Hazendonk <github.com@herrie.org>
 *
 * This program is free software: you can redistribute it and/or modify it
 * under the terms of the GNU General Public License version 3, as published
 * by the Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful, but
 * WITHOUT ANY WARRANTY; without even the implied warranties of
 * MERCHANTABILITY, SATISFACTORY QUALITY, or FITNESS FOR A PARTICULAR
 * PURPOSE.  See the GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program.  If not, see <http://www.gnu.org/licenses/>.
 *
 * SPDX-License-Identifier: GPL-3.0-only
 */

.pragma library

/*
 * The picture editor's arithmetic, apart from the screen.
 *
 * An edit is { turns, mirrored, crop, effect, brightness, contrast,
 * saturation }. The picture is mirrored left to right first (when
 * mirrored), then turned clockwise by quarter turns (0-3); crop is a
 * rectangle of what that shows, as fractions of its width and height
 * ({ x, y, w, h }, all 0-1), so it stays put when the picture is scaled.
 * Mirroring or flipping what is shown, or turning it, moves the crop with
 * the picture.
 */

function fullCrop() {
    return { x: 0, y: 0, w: 1, h: 1 };
}

function newEdit() {
    return { turns: 0, mirrored: false, crop: fullCrop(), effect: "none", brightness: 0, contrast: 0, saturation: 0 };
}

function _copy(e) {
    var c = {};
    for (var k in e)
        c[k] = e[k];
    c.crop = { x: e.crop.x, y: e.crop.y, w: e.crop.w, h: e.crop.h };
    return c;
}

// The edit with one thing changed: name ("effect", "brightness", "crop", ...) to value.
function set(e, name, value) {
    var c = _copy(e);
    c[name] = value;
    return c;
}

function _mod4(n) {
    return ((n % 4) + 4) % 4;
}

// A quarter turn clockwise (-1: anticlockwise) of what is shown.
function turn(e, dir) {
    var c = _copy(e);
    var r = e.crop;
    c.turns = _mod4(e.turns + (dir < 0 ? -1 : 1));
    c.crop = dir < 0 ? { x: r.y, y: 1 - r.x - r.w, w: r.h, h: r.w }
                     : { x: 1 - r.y - r.h, y: r.x, w: r.h, h: r.w };
    return c;
}

// Left to right, as in a mirror: what is shown mirrored is the picture
// mirrored once more, turned the other way.
function mirror(e) {
    var c = _copy(e);
    c.turns = _mod4(-e.turns);
    c.mirrored = !e.mirrored;
    c.crop = { x: 1 - e.crop.x - e.crop.w, y: e.crop.y, w: e.crop.w, h: e.crop.h };
    return c;
}

// Upside down: a mirror and half a turn.
function flip(e) {
    var c = _copy(e);
    c.turns = _mod4(2 - e.turns);
    c.mirrored = !e.mirrored;
    c.crop = { x: e.crop.x, y: 1 - e.crop.y - e.crop.h, w: e.crop.w, h: e.crop.h };
    return c;
}

// The size of the picture as shown, turned: [width, height].
function turnedSize(w, h, turns) {
    return turns % 2 === 1 ? [h, w] : [w, h];
}

/*
 * The effects, as Qt's MultiEffect takes them: brightness, contrast and
 * saturation from -1 to 1, a colour laid over the picture by its
 * brightness (colorization, 0-1).
 */
var effects = [
    { key: "none", label: "Original" },
    { key: "bw", label: "Black & White", saturation: -1 },
    // Colorization takes the colour out itself, and puts the tint in by brightness.
    { key: "sepia", label: "Sepia", colorization: 1, color: "#e0b583", brightness: 0.05 },
    { key: "vivid", label: "Vivid", saturation: 0.45, contrast: 0.15 },
    { key: "fade", label: "Fade", saturation: -0.35, contrast: -0.3, brightness: 0.06 },
    { key: "warm", label: "Warm", colorization: 0.2, color: "#ff9a3c", saturation: 0.1 },
    { key: "cool", label: "Cool", colorization: 0.2, color: "#3c8cff" }
];

function effect(key) {
    for (var i = 0; i < effects.length; i++)
        if (effects[i].key === key)
            return effects[i];
    return effects[0];
}

function _clamp(v, lo, hi) {
    return Math.min(hi, Math.max(lo, v));
}

// What MultiEffect is given: the effect with the sliders on top.
function look(e) {
    var fx = effect(e.effect);
    return {
        brightness: _clamp((fx.brightness || 0) + (e.brightness || 0), -1, 1),
        contrast: _clamp((fx.contrast || 0) + (e.contrast || 0), -1, 1),
        saturation: _clamp((fx.saturation || 0) + (e.saturation || 0), -1, 1),
        colorization: fx.colorization || 0,
        color: fx.color || "#ffffff"
    };
}

// Nothing for MultiEffect to do: the picture is drawn as it is.
function plain(e) {
    var l = look(e);
    return l.brightness === 0 && l.contrast === 0 && l.saturation === 0 && l.colorization === 0;
}

function isCropped(e) {
    var r = e.crop;
    return r.x > 0 || r.y > 0 || r.w < 1 || r.h < 1;
}

function changed(e) {
    return e.turns !== 0 || e.mirrored || isCropped(e) || !plain(e);
}

/*
 * A corner of the crop dragged ("tl", "tr", "bl", "br"), or the whole of it
 * ("move"), by dx, dy pixels of the picture shown width x height. aspect is
 * width / height to keep to, 0 for any. The rectangle stays inside the
 * picture and at least min pixels a side. Pixels in, pixels out.
 */
function dragCrop(r, part, dx, dy, aspect, width, height, min) {
    var x = r.x, y = r.y, w = r.w, h = r.h;
    if (part === "move") {
        return { x: _clamp(x + dx, 0, width - w), y: _clamp(y + dy, 0, height - h), w: w, h: h };
    }
    var left = part === "tl" || part === "bl";
    var top = part === "tl" || part === "tr";
    // The corner that does not move.
    var ax = left ? x + w : x;
    var ay = top ? y + h : y;
    // How far the picture lets it go from there.
    var roomW = left ? ax : width - ax;
    var roomH = top ? ay : height - ay;
    var nw = _clamp(w + (left ? -dx : dx), Math.min(min, roomW), roomW);
    var nh = _clamp(h + (top ? -dy : dy), Math.min(min, roomH), roomH);
    if (aspect > 0) {
        // The longer of the two the finger asked for, within the room.
        if (nw / nh > aspect)
            nh = nw / aspect;
        else
            nw = nh * aspect;
        if (nw > roomW) {
            nw = roomW;
            nh = nw / aspect;
        }
        if (nh > roomH) {
            nh = roomH;
            nw = nh * aspect;
        }
    }
    return { x: left ? ax - nw : ax, y: top ? ay - nh : ay, w: nw, h: nh };
}

// The largest rectangle of width / height aspect in the middle of the
// picture (fractions); aspect 0 is the whole picture.
function centredCrop(aspect, width, height) {
    if (!(aspect > 0) || !(width > 0) || !(height > 0))
        return fullCrop();
    var w = width, h = width / aspect;
    if (h > height) {
        h = height;
        w = h * aspect;
    }
    return { x: (width - w) / 2 / width, y: (height - h) / 2 / height, w: w / width, h: h / height };
}

/*
 * The picture written: its pixels as shown, cropped. width x height is the
 * picture as loaded, before turning. [x, y, width, height] in pixels of
 * the turned picture, whole pixels, at least 1.
 */
function outputRect(e, width, height) {
    var s = turnedSize(width, height, e.turns);
    var x = Math.round(e.crop.x * s[0]);
    var y = Math.round(e.crop.y * s[1]);
    var w = Math.max(1, Math.min(s[0] - x, Math.round(e.crop.w * s[0])));
    var h = Math.max(1, Math.min(s[1] - y, Math.round(e.crop.h * s[1])));
    return [x, y, w, h];
}

function _two(n) {
    return (n < 10 ? "0" : "") + n;
}

/*
 * Where an edited copy goes: beside the picture, "<name>_edited_<date>_<time>"
 * - never over it. PNG stays PNG; anything else is written as JPEG (Qt
 * writes neither GIF nor, without its plugin, WebP).
 */
function editedPath(path, date) {
    var s = String(path || "");
    var slash = s.lastIndexOf("/");
    var dir = s.substring(0, slash + 1);
    var name = s.substring(slash + 1);
    var dot = name.lastIndexOf(".");
    var base = dot > 0 ? name.substring(0, dot) : name;
    var ext = dot > 0 ? name.substring(dot + 1).toLowerCase() : "";
    var d = date || new Date();
    var stamp = d.getFullYear() + _two(d.getMonth() + 1) + _two(d.getDate()) + "_"
              + _two(d.getHours()) + _two(d.getMinutes()) + _two(d.getSeconds());
    return dir + base + "_edited_" + stamp + "." + (ext === "png" ? "png" : "jpg");
}

// A picture the editor can work on: one of the device's, with its file.
function canEdit(item) {
    return !!item && item.mediaType !== "video" && !!item.path && item.original !== "remote"
           && !(item.accountId && item.accountId !== "local" && item.type !== "local");
}
