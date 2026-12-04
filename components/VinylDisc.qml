import QtQuick

// A record for the onboarding pages: grooves, two sheen wedges that show it turning, a rim and,
// unless the page puts something of its own in the middle, the honey label with its spindle hole.
// Painted once per size; turn it with `rotation`.
Canvas {
    id: root
    property bool paintLabel: true
    antialiasing: true
    onWidthChanged: requestPaint()
    onPaintLabelChanged: requestPaint()
    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        var r = width / 2;
        ctx.translate(r, r);
        ctx.beginPath(); ctx.arc(0, 0, r, 0, Math.PI * 2);
        ctx.fillStyle = "#15100A"; ctx.fill();
        ctx.lineWidth = 1;
        for (var g = r * 0.36; g < r * 0.97; g += r * 0.028) {
            ctx.beginPath(); ctx.arc(0, 0, g, 0, Math.PI * 2);
            ctx.strokeStyle = "rgba(255, 236, 200, " + (0.035 + 0.03 * Math.sin(g * 0.37)) + ")";
            ctx.stroke();
        }
        for (var s = 0; s < 2; s++) {
            var a = s * Math.PI;
            ctx.beginPath(); ctx.moveTo(0, 0);
            ctx.arc(0, 0, r * 0.97, a - 0.32, a + 0.32);
            ctx.closePath();
            ctx.fillStyle = "rgba(255, 236, 200, 0.05)"; ctx.fill();
        }
        if (root.paintLabel) {
            ctx.beginPath(); ctx.arc(0, 0, r * 0.32, 0, Math.PI * 2);
            ctx.fillStyle = "#DEB06C"; ctx.fill();
            ctx.lineWidth = 2.5; ctx.strokeStyle = "#2A1D0E"; ctx.stroke();
            ctx.beginPath(); ctx.arc(0, 0, r * 0.22, 0.3, Math.PI * 1.7);
            ctx.lineWidth = 1.5; ctx.strokeStyle = "rgba(42, 29, 14, 0.45)"; ctx.stroke();
            ctx.beginPath(); ctx.arc(0, 0, r * 0.035, 0, Math.PI * 2);
            ctx.fillStyle = "#15100A"; ctx.fill();
        }
        ctx.beginPath(); ctx.arc(0, 0, r - 1, 0, Math.PI * 2);
        ctx.lineWidth = 2; ctx.strokeStyle = "rgba(255, 236, 200, 0.14)"; ctx.stroke();
    }
}
