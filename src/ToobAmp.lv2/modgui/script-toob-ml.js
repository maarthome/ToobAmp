function (event, funcs)
{
    // The model file property. mod-ui numbers effect.parameters over every patch
    // property the plugin has, so the template's parameters.0 slot is only correct
    // while modelFile is the plugin's single property: check it rather than trust it.
    var MODEL_URI = 'http://two-play.com/plugins/toob-ml#modelFile';

    function check_model_slot (icon)
    {
        var q = window.jQuery || window.$;
        if (!q) return;
        icon.find ('.toob-model-slot').each (function () {
            var g = q(this);
            var uri = g.find ('.mod-enumerated').attr ('mod-parameter-uri') || '';
            if (uri !== MODEL_URI) {
                g.hide ();     // some other property landed in this slot
            }
        });
    }

    // trimOut is the plugin's input level, in dB over [-35 .. +10].
    function set_meter (icon, db)
    {
        var MIN = -35.0, MAX = 10.0;
        var v = (db - MIN) / (MAX - MIN);
        if (!(v >= 0)) v = 0;
        if (v > 1) v = 1;
        icon.find ('.toob-vu-bar').css ('height', (v * 100).toFixed (1) + '%');
    }

    // The model decides whether its gain input exists; the native UI hides the
    // knob when it does not, so do the same here.
    function set_gain_enable (icon, value)
    {
        if (value) {
            icon.find ('.toob-gain').removeClass ('toob-hidden');
        } else {
            icon.find ('.toob-gain').addClass ('toob-hidden');
        }
    }

    // Shows the loaded file's name, and keeps its full path where the folder
    // browser can find it.
    function set_path (icon, role, value, empty)
    {
        var target = icon.find ('[toob-role=' + role + ']');
        target.attr ('data-path', value || '');
        if (!value || value == 'None')
            target.text (empty);
        else
            target.text (value.split('\\').pop().split('/').pop().substring(0, 48));
    }

    // Folder browsing over MOD's flat file list, plus the folder button that
    // opens it. Ported from the Ratatouille GUI so both plugins browse the same
    // way: from the folder of the loaded file, up to the user-files folder, and
    // down into any folder below it.
    //
    // MOD's own option rows stay in the DOM with their handlers intact and are
    // shown per folder; the folder rows and the folder button are ours. Paths
    // arrive with the host's separator, '\' on MOD Desktop for Windows and '/'
    // on the pedal, so every path is normalised before it is used as a tree key.
    function setup_browser (icon)
    {
        var q = window.jQuery || window.$;
        var ALLTYPES = 'nammodel,aidadspmodel,nam,aidiax,json,ir,cabsim,wav,audio,audioloop,audiotrack,audiosample,speakercab,midiclip,h2drumkit,sf2,sfz,audiorecording';
        if (!q || icon.attr ('data-browser') == '1') return;
        icon.attr ('data-browser', '1');

        function clean (p) { return (p || '').replace (/^dir:\/\//, '').replace (/\\/g, '/'); }
        function up (p) { var i = p.lastIndexOf ('/'); return i < 0 ? '' : p.substring (0, i); }

        var leaves = {}, known = {}, groups = [], root = null;

        icon.find ('.mod-enumerated').each (function () {
            var e = q(this), list = e.find ('.mod-enumerated-list');
            var opts = list.find ('[mod-role=enumeration-option]');
            if (opts.length == 0) return;
            opts.each (function () {
                var o = q(this), raw = o.attr ('mod-parameter-value') || '';
                if (raw.indexOf ('dir://') == 0)
                {
                    // mod-ui lists the folders as well; they are the tree here,
                    // not entries to pick
                    o.attr ('data-kind', 'dir');
                    leaves[clean (raw)] = true;
                }
                else if (/^[a-z0-9+.-]+:\/\//i.test (raw))
                    o.attr ('data-kind', 'special');     // MOD's own 'Browse tones'
                else
                {
                    o.attr ('data-kind', 'file');
                    o.attr ('data-dir', up (clean (raw)));
                    leaves[up (clean (raw))] = true;
                }
            });
            groups.push ({e: e, list: list, opts: opts,
                          sel: e.find ('.mod-enumerated-selected'), dir: null});
        });
        if (groups.length == 0) return;

        // one tree for the whole pedal, so every row browses the same structure
        for (var d in leaves)
        {
            if (root === null) { root = d; continue; }
            while (root.length && d != root && d.substring (0, root.length + 1) != root + '/')
                root = up (root);
        }
        if (!root) return;
        var uf = root.toLowerCase ().indexOf ('/user-files');
        if (uf > 0) root = root.substring (0, uf + 11);

        function note (dir)
        {
            var c = dir, fresh = false;
            while (c.length > root.length && c.indexOf (root + '/') == 0)
            {
                if (!known[c]) { known[c] = true; fresh = true; }
                c = up (c);
            }
            return fresh;
        }
        for (var l in leaves) note (l);

        function add_row (g, label, dir)
        {
            q('<div class="mod-browser-row"></div>').text (label)
                .on ('mousedown click', function (ev) {
                    ev.stopPropagation ();
                    ev.preventDefault ();
                    render (g, dir);
                })
                .prependTo (g.list);
        }

        function render (g, dir)
        {
            g.dir = dir;
            g.list.find ('.mod-browser-row').remove ();
            // a folder holds what is in it: the folders below it, added as rows
            // further down, and its own files -- nothing from deeper in
            g.opts.each (function () {
                var o = q(this), k = o.attr ('data-kind');
                if (k == 'special') o.show ();
                else if (k == 'dir') o.hide ();
                else if (o.attr ('data-dir') == dir) o.show ();
                else o.hide ();
            });
            var names = [];
            for (var f in known)
                if (up (f) == dir) names.push (f.substring (dir.length + 1));
            names.sort (function (a, b) { return a.toLowerCase () > b.toLowerCase () ? 1 : -1; });
            for (var i = names.length - 1; i >= 0; i--)
                add_row (g, '/' + names[i], dir + '/' + names[i]);
            if (dir != root)
                add_row (g, '.. (up)', up (dir));
        }

        function dir_of (g)
        {
            var d = up (clean (g.sel.attr ('data-path') || ''));
            while (d.length > root.length && !known[d]) d = up (d);
            return (d == root || known[d]) ? d : root;
        }

        function open_list (g)  { render (g, dir_of (g)); g.list.addClass ('toob-open').show (); }
        function close_list (g) { g.list.removeClass ('toob-open').hide (); }
        function toggle_list (g) { if (g.list.hasClass ('toob-open')) close_list (g); else open_list (g); }

        for (var i = 0; i < groups.length; i++) (function (g) {
            q('<div class="mod-folder-btn" title="Browse folders"></div>')
                .on ('mousedown', function (ev) {
                    ev.stopPropagation ();
                    ev.preventDefault ();
                    toggle_list (g);
                })
                .on ('click dblclick', function (ev) {
                    ev.stopPropagation ();
                    ev.preventDefault ();
                })
                .appendTo (g.e.parent ());
            // A click on the file-name box opens the list. This listens in the
            // capture phase, ahead of mod-ui's own toggle, so the two cannot
            // cancel each other out.
            g.e[0].addEventListener ('click', function (ev) {
                var t = ev.target;
                if (!g.sel[0].contains (t) && t !== g.sel[0]) return;
                ev.stopPropagation ();
                ev.preventDefault ();
                toggle_list (g);
            }, true);
            // choosing a file closes the list again
            g.list.on ('click', '[mod-role=enumeration-option]', function () {
                var o = q(this);
                if (o.attr ('data-kind') == 'file') setTimeout (function () { close_list (g); }, 0);
            });
            render (g, root);
        }) (groups[i]);

        // a list opened by the folder button closes again on a click elsewhere
        q(document).on ('mousedown', function (ev) {
            for (var i = 0; i < groups.length; i++)
                if (groups[i].list.hasClass ('toob-open')
                    && !q.contains (groups[i].e.parent ()[0], ev.target))
                    close_list (groups[i]);
        });

        // folders mod-ui knows from other file types, so the tree reads the
        // same here as on the pedal's own display
        q.getJSON ('/files/list?types=' + encodeURIComponent (ALLTYPES), function (data) {
            var files = (data && data.files) || [], fresh = false;
            for (var i = 0; i < files.length; i++)
                if (note (up (clean (files[i].fullname || ''))))
                    fresh = true;
            if (fresh)
                for (var j = 0; j < groups.length; j++)
                    render (groups[j], groups[j].dir || root);
        });
    }

    if (event.type == 'start') {
        try { check_model_slot (event.icon); setup_browser (event.icon); } catch (e) { }
        set_meter (event.icon, -35.0);
        if (event.ports) {
            for (var i = 0; i < event.ports.length; i++) {
                var p = event.ports[i];
                if (p.symbol == 'trimOut')    set_meter (event.icon, p.value);
                if (p.symbol == 'gainEnable') set_gain_enable (event.icon, p.value);
            }
        }
    } else if (event.type == 'change') {
        if (event.uri == MODEL_URI)       set_path (event.icon, 'model', event.value, 'None');
        else if (event.symbol == 'trimOut')    set_meter (event.icon, event.value);
        else if (event.symbol == 'gainEnable') set_gain_enable (event.icon, event.value);
    }
}
