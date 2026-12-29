"use strict";
// A raider's picture that can be turned: by dragging, or with the arrow keys. turnable(picture, sheet, turn):
//   picture  the <img> that shows them; it stays as it is until somebody touches it, and when anything is missing
//   sheet    the address of NAME-turn.webp, loaded only at the first touch, about 1 MB
//   turn     {frames, columns} of portraits.json
// The first view of the sheet is the one the picture shows. A view further is a turn towards the right of whoever looks.
function turnable(picture, sheet, turn) {
  const canvas = document.createElement("canvas"), views = new Image(), pen = canvas.getContext("2d");
  let at = 0, from = null, wanted = false, here = false;
  const show = () => {
    if (!here) return;
    const w = views.naturalWidth / turn.columns, h = views.naturalHeight / Math.ceil(turn.frames / turn.columns), i = ((Math.round(at) % turn.frames) + turn.frames) % turn.frames;
    canvas.width = w; canvas.height = h;                   // which also clears it
    pen.drawImage(views, i % turn.columns * w, Math.floor(i / turn.columns) * h, w, h, 0, 0, w, h);
  };
  const load = () => { if (!wanted) { wanted = true; views.src = sheet; } };
  views.onload = () => {
    const held = document.activeElement === picture;
    here = true; canvas.className = picture.className; show(); picture.replaceWith(canvas); ready(canvas);
    if (held) canvas.focus();
  };
  views.onerror = () => { wanted = false; };               // the next touch tries again
  // Across the whole picture is once round.
  const move = p => { at = from[1] + (p.clientX - from[0]) / ((here ? canvas : picture).clientWidth || 1) * turn.frames; show(); };
  const ENDS = ["pointerup", "pointercancel"], stop = () => { removeEventListener("pointermove", move); for (const end of ENDS) removeEventListener(end, stop); };
  const ready = e => {
    e.tabIndex = 0; e.style.touchAction = "pan-y"; e.style.cursor = "grab"; e.draggable = false;
    e.setAttribute("role", "img"); e.setAttribute("aria-label", (picture.alt || "The character") + ". Drag, or use the left and right arrow keys, to turn.");
    e.addEventListener("pointerenter", load); e.addEventListener("focus", load);
    e.addEventListener("pointerdown", p => { if (p.button) return; load(); from = [p.clientX, at];
      addEventListener("pointermove", move); for (const end of ENDS) addEventListener(end, stop); });
    e.addEventListener("keydown", k => { const way = { ArrowRight: 1, ArrowLeft: -1 }[k.key]; if (way) { k.preventDefault(); load(); at += way; show(); } });
  };
  ready(picture);
}
