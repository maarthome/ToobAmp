    // Digital compressor: the static transfer curve (DigitalCompressorDSP.hpp, hard knee, normalised so
    // 0 dBFS stays at 0 dBFS). Trim, Output and Dry/Wet are left out. The orange handle sets the
    // threshold, the green one the ratio. Drawn like the pi-Stomp display's compressor graph.
    var CP = { l: 14 * SC, r: 14 * SC, t: 30 * SC, b: 14 * SC };

    function cp_geom (canvas)
    {
        var W = canvas.width, H = canvas.height;
        return { x0: CP.l, y0: CP.t, w: W - CP.l - CP.r, h: H - CP.t - CP.b };
    }

    function cp_out (T, R, x)
    {
        var s = 1 - 1 / Math.max (1, R);
        return x - Math.max (x - T, 0) * s + Math.max (-T, 0) * s;
    }

    function cp_xr (T) { return T + (0 - T) * 0.6; }

    function cp_px (q, db) { return q.x0 + (db + 60) / 60 * q.w; }
    function cp_py (q, db) { return q.y0 + (0 - db) / 60 * q.h; }

    function plot_handles (canvas, v)
    {
        var q = cp_geom (canvas), T = v.threshold, R = v.ratio, xr = cp_xr (T);
        return [{ k: 'threshold', x: cp_px (q, T), y: cp_py (q, cp_out (T, R, T)) },
                { k: 'ratio', x: cp_px (q, xr), y: cp_py (q, cp_out (T, R, xr)) }];
    }

    function plot_drag (canvas, h, p, v)
    {
        var q = cp_geom (canvas), res = {};
        if (h.k == 'threshold') {
            var T = (p.x - q.x0) / q.w * 60 - 60;
            res.threshold = Math.round (Math.max (-60, Math.min (0, T)) * 10) / 10;
        } else {
            var xr = cp_xr (v.threshold), y = -(p.y - q.y0) / q.h * 60;
            var R = (y >= xr * 0.999) ? 1 : (xr / Math.min (y, -0.01));
            res.ratio = Math.round (Math.max (1, Math.min (20, R)) * 100) / 100;
        }
        return res;
    }

    function plot_custom (canvas, v)
    {
        var W = canvas.width, H = canvas.height, g = canvas.getContext ('2d'), q = cp_geom (canvas);
        var T = v.threshold, R = v.ratio, GRID = '#2e4036', FRAME = '#344e40', UNITY = '#4a6854', LABEL = '#96a89c';
        var CURVE = '#78f096', RET = '#ffff00';
        g.clearRect (0, 0, W, H);
        g.fillStyle = '#0b0f0d';
        g.fillRect (0, 0, W, H);
        g.fillStyle = '#000';
        g.fillRect (q.x0, q.y0, q.w, q.h);
        g.lineWidth = 1;
        for (var d = -54; d < 0; d += 6) {
            g.strokeStyle = GRID;
            var gx = Math.round (cp_px (q, d)) + 0.5, gy = Math.round (cp_py (q, d)) + 0.5;
            g.beginPath (); g.moveTo (gx, q.y0); g.lineTo (gx, q.y0 + q.h); g.stroke ();
            g.beginPath (); g.moveTo (q.x0, gy); g.lineTo (q.x0 + q.w, gy); g.stroke ();
        }
        plot_font (g, 10, LABEL);
        for (d = -48; d < 0; d += 12) {
            g.textAlign = 'center'; g.textBaseline = 'bottom';
            g.fillText ('' + d, Math.round (cp_px (q, d)), q.y0 + q.h - 3 * SC);
            g.textAlign = 'left'; g.textBaseline = 'middle';
            g.fillText ('' + d, q.x0 + 3 * SC, Math.round (cp_py (q, d)));
        }
        g.strokeStyle = GRID;
        g.strokeRect (q.x0 + 0.5, q.y0 + 0.5, q.w - 1, q.h - 1);
        g.strokeStyle = FRAME;
        [[0, 0, 1, 1], [1, 0, -1, 1], [0, 1, 1, -1], [1, 1, -1, -1]].forEach (function (c) {
            var cx = q.x0 + c[0] * (q.w - 1) + 0.5, cy = q.y0 + c[1] * (q.h - 1) + 0.5;
            g.beginPath (); g.moveTo (cx + c[2] * 8 * SC, cy); g.lineTo (cx, cy); g.lineTo (cx, cy + c[3] * 8 * SC); g.stroke ();
        });
        // 1:1 line
        g.setLineDash ([3 * SC, 3 * SC]);
        g.strokeStyle = UNITY;
        g.beginPath (); g.moveTo (cp_px (q, -60), cp_py (q, -60)); g.lineTo (cp_px (q, 0), cp_py (q, 0)); g.stroke ();
        g.setLineDash ([]);
        // curve
        g.strokeStyle = CURVE;
        g.lineWidth = 1.4 * SC;
        g.lineJoin = 'round';
        g.beginPath ();
        var pts = [-60, T, 0];
        for (var i = 0; i < pts.length; i++) {
            var x = pts[i], y = Math.max (-60, cp_out (T, R, x));
            if (i == 0) g.moveTo (cp_px (q, x), cp_py (q, y)); else g.lineTo (cp_px (q, x), cp_py (q, y));
        }
        g.stroke ();
        // gap between the 1:1 line and the curve at the threshold, then the reticule
        var hs = plot_handles (canvas, v), th = hs[0];
        g.lineWidth = 1;
        g.strokeStyle = UNITY;
        g.beginPath (); g.moveTo (th.x, cp_py (q, T)); g.lineTo (th.x, th.y); g.stroke ();
        g.strokeStyle = RET;
        g.lineWidth = 1;
        [[-1, 0], [1, 0], [0, -1], [0, 1]].forEach (function (c) {
            g.beginPath ();
            g.moveTo (th.x + c[0] * 3 * SC, th.y + c[1] * 3 * SC);
            g.lineTo (th.x + c[0] * 8 * SC, th.y + c[1] * 8 * SC);
            g.stroke ();
        });
        g.lineWidth = 1.5 * SC;
        g.beginPath (); g.arc (th.x, th.y, 6 * SC, 0, 2 * Math.PI); g.stroke ();
        // ratio handle
        var rh = hs[1];
        g.beginPath (); g.arc (rh.x, rh.y, 4 * SC, 0, 2 * Math.PI);
        g.fillStyle = CURVE; g.fill ();
        g.lineWidth = 1.5 * SC; g.strokeStyle = '#fff'; g.stroke ();
        // readout
        plot_font (g, 11, CURVE);
        g.textAlign = 'right'; g.textBaseline = 'top';
        g.fillText ('threshold ' + T.toFixed (1) + ' dB   ratio ' + (R >= 19.995 ? '20' : R.toFixed (1)) + ':1', W - 10 * SC, 8 * SC);
        plot_font (g, 9, '#7d7d7d');
        g.textAlign = 'left'; g.textBaseline = 'top';
        g.fillText ('INPUT / OUTPUT dBFS', 10 * SC, 9 * SC);
    }
