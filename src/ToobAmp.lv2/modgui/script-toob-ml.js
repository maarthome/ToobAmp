function (event, funcs)
{
    // The model file property. mod-ui numbers effect.parameters over every patch
    // property the plugin has, so the template's parameters.0 slot is only correct
    // while modelFile is the plugin's single property: check it rather than trust it.
    var MODEL_URI = 'http://two-play.com/plugins/toob-ml#modelFile';

    function check_model_slot (icon)
    {
        icon.find ('.toob-model-slot').each (function () {
            var q = window.jQuery || window.$;
            if (!q) return;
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

    if (event.type == 'start') {
        check_model_slot (event.icon);
        set_meter (event.icon, -35.0);
        if (event.ports) {
            for (var i = 0; i < event.ports.length; i++) {
                var p = event.ports[i];
                if (p.symbol == 'trimOut')    set_meter (event.icon, p.value);
                if (p.symbol == 'gainEnable') set_gain_enable (event.icon, p.value);
            }
        }
    } else if (event.type == 'change') {
        if (event.symbol == 'trimOut')    set_meter (event.icon, event.value);
        if (event.symbol == 'gainEnable') set_gain_enable (event.icon, event.value);
    }
}
