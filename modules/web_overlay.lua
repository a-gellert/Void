-- Web-only helpers that live outside the 16:9 canvas: the page letterbox
-- background and a true full-window portrait gate (the in-canvas overlay is
-- kept for native mobile, where the OS owns the page).
local M = {}

local visible = false
local last_title = nil
local last_hint = nil

local function run(code)
    if html5 and html5.run then
        local ok, res = pcall(html5.run, code)
        if ok then return res end
    end
    return nil
end

function M.install_background()
    run("(function(){var c='#02040a';document.documentElement.style.background=c;if(document.body)document.body.style.background=c;})()")
end

--- The page shows its own loading screen until the first playable frame.
function M.hide_loader()
    run("(function(){if(window.voidReady)voidReady();return true;})()")
end

function M.toggle_fullscreen()
    run("(function(){var d=document,e=d.getElementById('app-container')||d.documentElement;if(!d.fullscreenElement&&!d.webkitFullscreenElement){(e.requestFullscreen||e.webkitRequestFullscreen).call(e);}else{(d.exitFullscreen||d.webkitExitFullscreen).call(d);}return true;})()")
end

function M.is_portrait()
    local res = run("(window.innerHeight>window.innerWidth)?'1':'0'")
    return res == "1"
end

-- CSS env(safe-area-inset-*) is the only reliable source on mobile HTML5.
-- window.get_safe_area() is a native-platform API; on the web it reports zero.
function M.get_safe_insets()
    local res = run([[ (function(){
        var p=document.getElementById('void-safe-probe');
        if(!p){
            p=document.createElement('div');
            p.id='void-safe-probe';
            p.style.cssText='position:fixed;left:0;top:0;width:0;height:0;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left);';
            document.body.appendChild(p);
        }
        var s=getComputedStyle(p);
        var l=parseFloat(s.paddingLeft)||0, r=parseFloat(s.paddingRight)||0;
        var t=parseFloat(s.paddingTop)||0, b=parseFloat(s.paddingBottom)||0;
        return [l,r,t,b,window.innerWidth,window.innerHeight].join(',');
    })() ]])
    if not res then return nil end
    local l, r, t, b, w, h = string.match(res, "^([%d%.%-]+),([%d%.%-]+),([%d%.%-]+),([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)$")
    if not w then return nil end
    return { l = tonumber(l), r = tonumber(r), t = tonumber(t), b = tonumber(b), w = tonumber(w), h = tonumber(h) }
end

local GATE_JS = [[(function(t,h){
  var id='void-portrait-gate';
  var el=document.getElementById(id);
  if(!el){
    var st=document.createElement('style');
    st.textContent='#void-portrait-gate{position:fixed;inset:0;z-index:2147483647;background:radial-gradient(circle at 50% 40%,#0a2430 0%,#02040a 68%);color:#eafcff;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;padding:32px}#void-portrait-gate .vpg-phone{width:64px;height:104px;border:3px solid #26c6d3;border-radius:14px;position:relative;margin-bottom:28px;box-shadow:0 0 24px rgba(38,198,211,.55);animation:vpg-rot 1.9s ease-in-out infinite}#void-portrait-gate .vpg-phone:after{content:"";position:absolute;left:50%;bottom:7px;width:8px;height:8px;margin-left:-4px;border-radius:50%;background:#26c6d3}#void-portrait-gate .vpg-title{font-size:22px;font-weight:800;letter-spacing:.08em;margin-bottom:10px}#void-portrait-gate .vpg-hint{font-size:14px;color:#9fb4c8;max-width:420px;line-height:1.45}@keyframes vpg-rot{0%,20%{transform:rotate(0)}50%,80%{transform:rotate(90deg)}100%{transform:rotate(0)}}';
    document.head.appendChild(st);
    el=document.createElement('div');
    el.id=id;
    el.innerHTML='<div class="vpg-phone"></div><div class="vpg-title"></div><div class="vpg-hint"></div>';
    document.body.appendChild(el);
  }
  el.querySelector('.vpg-title').textContent=t;
  el.querySelector('.vpg-hint').textContent=h;
  el.style.display='flex';
})(__T__,__H__)]]

function M.set_portrait(show, title, hint)
    if not (html5 and html5.run) then return end
    if not show then
        if visible then
            run("(function(){var e=document.getElementById('void-portrait-gate');if(e)e.style.display='none';})()")
            visible = false
        end
        return
    end
    if visible and title == last_title and hint == last_hint then return end
    local js = GATE_JS
    local tq = string.format("%q", title or "")
    local hq = string.format("%q", hint or "")
    js = js:gsub("__T__", function() return tq end)
    js = js:gsub("__H__", function() return hq end)
    run(js)
    visible = true
    last_title = title
    last_hint = hint
end

return M
