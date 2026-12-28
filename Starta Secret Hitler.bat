@echo off
set "SH_FILE=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:SH_FILE,[Text.Encoding]::UTF8); $a=$t.IndexOf('#PS'+'#')+4; Invoke-Expression $t.Substring($a, $t.IndexOf('#HTML'+'#')-$a)"
pause
exit /b
#PS#
$ErrorActionPreference = 'Stop'
$Host.UI.RawUI.WindowTitle = 'Secret Hitler'
$raw = [IO.File]::ReadAllText($env:SH_FILE, [Text.Encoding]::UTF8)
$html = $raw.Substring($raw.LastIndexOf('#HTML' + '#') + 6).Trim()
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Runtime.InteropServices;
public class ShServer {
  class Box { public string Key = ""; public List<KeyValuePair<long, string>> Items = new List<KeyValuePair<long, string>>(); }
  static readonly object Gate = new object();
  static readonly Dictionary<string, Box> Boxes = new Dictionary<string, Box>();
  static long last = DateTime.UtcNow.Ticks / 10000;
  static byte[] page;
  static TcpListener listener;
  [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint flags);
  public static void StayAwake() { try { SetThreadExecutionState(0x80000003); } catch (Exception) { } }
  public static int Start(string html, int port) {
    page = Encoding.UTF8.GetBytes(html);
    for (int i = 0; i < 20; i++) {
      try {
        listener = new TcpListener(IPAddress.Any, port + i);
        listener.ExclusiveAddressUse = true;
        listener.Start(200);
        Thread t = new Thread(Accept); t.IsBackground = true; t.Start();
        return port + i;
      } catch (SocketException) { }
    }
    return 0;
  }
  static void Accept() {
    while (true) {
      try {
        TcpClient c = listener.AcceptTcpClient();
        Thread t = new Thread(delegate() { Serve(c); }, 262144); t.IsBackground = true; t.Start();
      } catch (Exception) { Thread.Sleep(50); }
    }
  }
  static void Serve(TcpClient c) {
    try {
      using (c) {
        c.NoDelay = true; c.ReceiveTimeout = 15000; c.SendTimeout = 15000;
        NetworkStream s = c.GetStream();
        List<byte> head = new List<byte>();
        while (true) {
          int b = s.ReadByte(); if (b < 0 || head.Count > 16000) return;
          head.Add((byte)b); int n = head.Count;
          if (n > 3 && head[n - 1] == 10 && head[n - 2] == 13 && head[n - 3] == 10) break;
        }
        string[] lines = Encoding.ASCII.GetString(head.ToArray()).Split(new string[] { "\r\n" }, StringSplitOptions.None);
        string[] first = lines[0].Split(' '); if (first.Length < 2) return;
        int len = 0;
        foreach (string l in lines) if (l.ToLowerInvariant().StartsWith("content-length:")) int.TryParse(l.Substring(15).Trim(), out len);
        if (len < 0 || len > 1000000) return;
        byte[] body = new byte[len]; int got = 0;
        while (got < len) { int r = s.Read(body, got, len - got); if (r <= 0) return; got += r; }
        string path = first[1], query = ""; int q = path.IndexOf('?');
        if (q >= 0) { query = path.Substring(q + 1); path = path.Substring(0, q); }
        if (path == "/") Reply(s, "200 OK", "text/html; charset=utf-8", page);
        else if (path == "/s" && first[0] == "POST") { Store(Encoding.UTF8.GetString(body)); Reply(s, "200 OK", "text/plain", new byte[0]); }
        else if (path == "/p") Reply(s, "200 OK", "text/plain; charset=utf-8", Encoding.UTF8.GetBytes(Wait(query)));
        else Reply(s, "404 Not Found", "text/plain", new byte[0]);
      }
    } catch (Exception) { }
  }
  static void Reply(NetworkStream s, string status, string type, byte[] data) {
    byte[] h = Encoding.ASCII.GetBytes("HTTP/1.1 " + status + "\r\nContent-Type: " + type + "\r\nContent-Length: " + data.Length + "\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n");
    byte[] all = new byte[h.Length + data.Length]; h.CopyTo(all, 0); data.CopyTo(all, h.Length);
    s.Write(all, 0, all.Length); s.Flush();
  }
  static Box Get(string topic) {
    Box b;
    if (!Boxes.TryGetValue(topic, out b)) { if (Boxes.Count > 2000) Boxes.Clear(); b = new Box(); Boxes[topic] = b; }
    return b;
  }
  // Varje rad: ämne, tab, meddelande. "in-" är en kö till värden, övriga ämnen sparar bara det senaste.
  static void Store(string text) {
    lock (Gate) {
      foreach (string line in text.Split('\n')) {
        int t = line.IndexOf('\t'); if (t < 1 || t > 200) continue;
        string topic = line.Substring(0, t); Box b = Get(topic);
        if (!topic.StartsWith("in-")) b.Items.Clear(); else if (b.Items.Count > 300) b.Items.RemoveAt(0);
        b.Items.Add(new KeyValuePair<long, string>(++last, line.Substring(t + 1)));
      }
      Monitor.PulseAll(Gate);
    }
  }
  static string Wait(string query) {
    string topic = "", key = ""; long after = 0;
    foreach (string part in query.Split('&')) {
      if (part.StartsWith("t=")) topic = part.Substring(2);
      if (part.StartsWith("k=")) key = part.Substring(2);
      if (part.StartsWith("a=")) long.TryParse(part.Substring(2), out after);
    }
    DateTime end = DateTime.UtcNow.AddSeconds(15);
    lock (Gate) {
      while (true) {
        Box b = Get(topic);
        if (topic.StartsWith("in-")) { if (b.Key == "") b.Key = key; if (b.Key != key) return "0"; }
        StringBuilder o = new StringBuilder(); long top = after;
        foreach (KeyValuePair<long, string> m in b.Items) if (m.Key > after) { o.Append('\n').Append(m.Value); top = m.Key; }
        int left = (int)(end - DateTime.UtcNow).TotalMilliseconds;
        if (o.Length > 0 || left <= 0) return top + o.ToString();
        Monitor.Wait(Gate, left);
      }
    }
  }
}
'@

# Datorns adress på hemmanätet: helst wifi eller kabel med en router, inte VPN eller virtuella kort.
$found = @()
foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
  if ($n.OperationalStatus -ne 'Up' -or $n.NetworkInterfaceType -eq 'Loopback') { continue }
  $p = $n.GetIPProperties()
  $score = 0
  if (@($p.GatewayAddresses | Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' -and $_.Address.ToString() -ne '0.0.0.0' }).Count) { $score += 4 }
  if ("$($n.NetworkInterfaceType)" -match 'Wireless|Ethernet') { $score += 2 }
  if ("$($n.Description) $($n.Name)" -match 'Virtual|VPN|Hyper-V|vEthernet|TAP|WireGuard|Tailscale|VMware|Bluetooth') { $score -= 5 }
  foreach ($a in $p.UnicastAddresses) {
    $ip = $a.Address.ToString()
    if ($a.Address.AddressFamily -eq 'InterNetwork' -and $ip -notlike '169.254.*' -and $ip -notlike '127.*') { $found += [pscustomobject]@{ Ip = $ip; Score = $score } }
  }
}
$ips = @($found | Sort-Object Score -Descending | ForEach-Object { $_.Ip })
if (-not $ips.Count) { Write-Host 'Datorn är inte ansluten till något nätverk. Anslut till wifi och starta igen.' -ForegroundColor Yellow; return }

$port = [ShServer]::Start($html, 8080)
if (-not $port) { Write-Host 'Spelet kunde inte starta, eftersom portarna 8080-8099 är upptagna.' -ForegroundColor Yellow; return }
$url = "http://$($ips[0]):$port/"
Write-Host ''
Write-Host '  Secret Hitler är igång' -ForegroundColor Green
Write-Host ''
Write-Host "  Adress:  $url" -ForegroundColor Cyan
if ($ips.Count -gt 1) { Write-Host "  Fungerar den inte på mobilerna? Prova: $(($ips | Select-Object -Skip 1 | ForEach-Object { "http://${_}:$port/" }) -join '  ')" }
Write-Host ''
Write-Host '  Mobilerna måste vara på samma wifi som datorn.'
Write-Host '  Om Windows frågar om brandväggen: välj Tillåt åtkomst.'
Write-Host '  Låt det här fönstret vara öppet medan ni spelar. Stäng det när ni är klara.'
if (-not $env:SH_TEST) { Start-Process $url }
while ($true) { [ShServer]::StayAwake(); Start-Sleep -Seconds 20 }
#HTML#
<!DOCTYPE html>
<html lang="sv"><head><meta charset="utf-8"><title>Secret Hitler</title>
<meta name="claude:search" content="Secret Hitler på svenska: ett digitalt sällskapsspel med dolda roller för 5–10 spelare runt samma bord. Man skriver in spelarna i sittordning, får en hemlig roll, röstar om regeringar och antar lagar. Mörk affischstil i rött, blått och gult. Bluffspel, social deduction, party game.">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><meta name="theme-color" content="#211a1c"><meta name="robots" content="noindex">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Grenze+Gotisch:wght@800&family=Jost:wght@400;500;600;700&display=swap">
<style>
:root{color-scheme:dark;--bg:#211a1c;--deep:#171214;--ink:#f6ead2;--dim:#c3b3a0;--line:#54434a;--lib:#2f87a8;--fas:#d23f2c;--sun:#f0b93a;--card:#f6ead2;--cardink:#231b1d}
*{box-sizing:border-box;min-width:0}
html{background:var(--bg);-webkit-text-size-adjust:100%}
body{margin:0;background:var(--bg);color:var(--ink);font:17px/1.45 "Jost",system-ui,sans-serif;overflow-x:clip;min-height:100dvh}
#app{max-width:560px;margin:auto;padding:max(12px,env(safe-area-inset-top)) max(16px,env(safe-area-inset-right)) calc(32px + env(safe-area-inset-bottom)) max(16px,env(safe-area-inset-left))}
h1,h2,h3{font-family:"Grenze Gotisch","Jost",serif;font-weight:800;line-height:1.05;margin:0;text-wrap:balance}
h1{font-size:58px}h2{font-size:35px}h3{font-size:25px}p{margin:8px 0}
button,input{font:inherit;color:inherit}
button{cursor:pointer;min-height:48px;border:0;border-radius:6px;padding:10px 16px;background:#3b2e33;color:var(--ink);font-weight:600;touch-action:manipulation}
button:focus-visible,input:focus-visible,a:focus-visible,summary:focus-visible{outline:3px solid var(--sun);outline-offset:2px}
button:disabled{opacity:.4;cursor:default}
.go{background:var(--sun);color:#231b1d;width:100%;font-size:19px;min-height:56px}
.plain{background:none;text-decoration:underline;text-underline-offset:4px;font-weight:500;color:var(--dim)}
.wide{width:100%}.stack>*+*{margin-top:12px}.dim{color:var(--dim)}.small{font-size:15px}
.hero{margin:calc(-1*max(12px,env(safe-area-inset-top))) calc(50% - 50vw) 20px;background:var(--fas);overflow:hidden}
.hero svg{display:block;width:100%;height:min(46dvh,400px)}
input{width:100%;min-height:48px;background:var(--deep);border:2px solid var(--line);border-radius:6px;padding:8px 12px;font-size:17px}
.code{font-family:"Jost",sans-serif;font-weight:700;font-size:40px;letter-spacing:.08em;line-height:1}
.codein{text-transform:uppercase;font-size:24px;text-align:center;letter-spacing:.12em}
.names{list-style:none;padding:0;margin:0;display:grid;gap:8px}
.names li{display:grid;grid-template-columns:26px minmax(0,1fr) 44px 44px 44px;gap:6px;align-items:center}
.names button{padding:0;min-height:48px}.num{text-align:center;color:var(--dim)}
.top{display:flex;align-items:center;gap:10px;justify-content:space-between;min-height:48px;margin-bottom:8px}
.top b{font-family:"Grenze Gotisch",serif;font-weight:800;font-size:24px}
.bad{background:var(--sun);color:#231b1d;border-radius:6px;padding:10px 14px;margin:0 0 12px;font-weight:600}
.task{background:var(--card);color:var(--cardink);border-radius:10px;padding:18px 16px;margin-bottom:16px}
.task .dim{color:#66564f}.task button:not(.go){background:#e3d3b4;color:var(--cardink)}.task .go{background:var(--cardink);color:var(--card)}
.task .plain:not(.go){background:none;color:var(--cardink)}
.wait{background:var(--deep)}.wait,.wait .dim{color:var(--ink)}
.pick{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.pick button{min-height:54px;overflow-wrap:anywhere}
.task button.on:not(.go){background:var(--sun);box-shadow:inset 0 0 0 3px var(--cardink)}
.hand{padding-top:10px;display:flex;gap:10px;justify-content:center}
.task button.law,.law{flex:0 1 128px;aspect-ratio:5/7;padding:10px 6px;border-radius:8px;color:#fff;display:flex;flex-direction:column;align-items:center;justify-content:space-between;font-family:"Grenze Gotisch",serif;font-size:18px;line-height:1.05;text-align:center;font-weight:800}
.task .law.L{background:#236f8c}.task .law.F{background:#b93222}.law svg{width:62%;fill:currentColor}
.task button.law.on{background:#236f8c;box-shadow:0 0 0 4px var(--card),0 0 0 8px var(--cardink);transform:translateY(-6px)}.task button.law.F.on{background:#b93222}
.vote{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.task .vote button{min-height:104px;font:800 46px/1 "Grenze Gotisch",serif}
.board{display:grid;gap:12px;margin-bottom:18px}
.track{padding:10px 12px 12px;border-radius:10px}.track.L{background:#1f647e}.track.F{background:#a42c1e}
.track header{display:flex;justify-content:space-between;align-items:baseline;margin-bottom:8px}
.slots{display:grid;gap:6px;grid-template-columns:repeat(var(--n),minmax(0,1fr))}
.slot{aspect-ratio:5/7;border-radius:5px;background:#0004;display:grid;place-items:center;text-align:center;font-size:13px;line-height:1.1;color:#fff}
.slot svg{width:66%;fill:currentColor}.slot.full{background:var(--card)}.L .slot.full{color:#1f647e}.F .slot.full{color:#a42c1e}
.slot .pw{width:58%;fill:none;stroke:#fff;stroke-width:3;stroke-linecap:round;stroke-linejoin:round}
.meta{display:flex;justify-content:space-between;align-items:center;gap:12px;font-size:15px}
.dots{display:inline-flex;gap:6px;vertical-align:middle;margin-left:8px}.dots i{width:16px;height:16px;border-radius:50%;border:2px solid var(--sun)}.dots i.on{background:var(--sun)}
.table{position:relative;width:100%;aspect-ratio:1/.92;margin:4px 0 14px}
.table .top-t{position:absolute;inset:21% 22%;border-radius:50%;background:#5d3a2a;box-shadow:inset 0 0 0 8px #4a2c20;display:grid;place-items:center;text-align:center;padding:14px;font-size:15px;line-height:1.25}
.seat{position:absolute;width:26%;transform:translate(-50%,-50%);text-align:center;font-size:15px;line-height:1.15}
.table.many{aspect-ratio:1/1.2}.many .seat{width:22.5%;font-size:14px}.many .top-t{inset:26% 23%}
.seat b{display:block;font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.seat .pill{display:block;border-radius:6px;padding:6px 4px;background:#3b2e33}
.seat small{display:block;font-size:13px;font-weight:500}
.seat.pres .pill{background:var(--sun);color:#231b1d}.seat.chan .pill{background:var(--card);color:#231b1d}
.seat.dead .pill{background:none;color:var(--dim);text-decoration:line-through}.seat.me b::after{content:" (du)";font-weight:400}
.who{display:grid;grid-template-columns:repeat(auto-fill,minmax(130px,1fr));gap:4px 14px;margin:8px 0}
.who div{display:flex;justify-content:space-between;gap:8px}.ja{color:#8fd0e6}.nej{color:#ff9a88}.task .ja{color:#1f647e}.task .nej{color:#a42c1e}
details{border-top:1px solid var(--line);padding:4px 0}summary{min-height:44px;display:flex;align-items:center;font-weight:600;cursor:pointer}
summary::before{content:"+";width:22px;color:var(--sun);font-size:22px}details[open]>summary::before{content:"–"}
.role{border-radius:12px;padding:20px 16px;color:#fff;text-align:center}.role.L{background:#236f8c}.role.F,.role.H{background:#a42c1e}
.role svg{width:120px;height:120px;fill:currentColor}.role p{margin:8px 0 0}
dialog{border:0;border-radius:12px;padding:16px;width:min(440px,calc(100vw - 24px));background:var(--bg);color:var(--ink);box-shadow:0 0 0 2px var(--line)}dialog::backdrop{background:#000b}
.qr{background:#fff;padding:12px;border-radius:8px;width:min(230px,70%);margin:12px auto}.qr svg{display:block;width:100%;height:auto}
.link{overflow-wrap:anywhere;font-size:15px}.dead-n{padding:10px 14px;background:var(--deep);border-radius:8px;margin-bottom:12px}
.free{display:grid;gap:8px}.free button{display:flex;justify-content:space-between;align-items:center;width:100%;text-align:left}.free .mine{background:var(--sun);color:#231b1d}
.end{border-radius:12px;padding:22px 16px;color:#fff;margin-bottom:16px}.end.L{background:#236f8c}.end.F{background:#a42c1e}.end h1{font-size:44px}
a{color:var(--sun)}
@media(prefers-reduced-motion:no-preference){.task button.law{transition:transform .15s}}

/* Tryckt kartong: ramar, papper och kortbaksidor */
:root{--paper:repeating-linear-gradient(0deg,#0000 0 3px,#7a5a3008 3px 4px),repeating-linear-gradient(90deg,#0000 0 5px,#7a5a3008 5px 6px)}
.task:not(.wait){background-image:var(--paper);box-shadow:0 5px 0 #0006}
.track{border:3px solid var(--card);outline:3px solid #0005;border-radius:8px;box-shadow:0 5px 0 3px #0006;margin:3px}
.track header{border-bottom:2px solid #f6ead266;padding-bottom:6px}
.slot{border:2px dashed #f6ead277}.slot span{display:grid;justify-items:center;gap:3px;font-size:12px;letter-spacing:-.02em}.slot .pw{width:26px}
.slot.full{border:2px solid var(--card);box-shadow:inset 0 0 0 2px var(--card),inset 0 0 0 4px currentColor;background-image:var(--paper);transform:rotate(-1.5deg)}.slot.full:nth-child(even){transform:rotate(1.5deg)}
.F .slot{aspect-ratio:4/6.4}
.task button.law,.law{border:4px solid var(--card);outline:2px solid #0003;box-shadow:0 3px 0 #0005}
.role{border:6px solid var(--card);outline:2px solid #0004;border-radius:12px;padding:0 0 16px;overflow:hidden;min-height:480px;box-shadow:0 5px 0 #0005}
.role svg{width:100%;height:auto;display:block;border-bottom:5px solid var(--card);margin-bottom:12px}.role p{padding:0 14px}.role h2{font-size:42px}
.back{width:112px;aspect-ratio:5/7;margin:0 auto 4px;border-radius:9px;border:5px solid #fff8e6;outline:2px solid #0003;box-shadow:0 4px 0 #0004;display:grid;place-items:center;background:repeating-linear-gradient(45deg,#33191b 0 8px,#45242a 8px 16px)}.back svg{width:62%;fill:var(--sun)}
.task .vote button:not(.go){background:#fff8e6;border:2px solid var(--cardink);box-shadow:inset 0 0 0 4px #fff8e6,inset 0 0 0 5px var(--cardink),0 4px 0 #0004;border-radius:3px;min-height:128px;display:grid;place-content:center;gap:8px}.task .vote button.on:not(.go){background:var(--sun);box-shadow:inset 0 0 0 4px var(--sun),inset 0 0 0 7px var(--cardink)}
.vote small{font:600 13px "Jost",sans-serif}
.table .top-t{background:repeating-radial-gradient(ellipse at 30% 20%,#653f2d 0 9px,#5d3a2a 9px 18px)}
</style><script>self.SH_LOCAL = true</script></head><body><main id="app"></main><dialog id="dlg" aria-label="Dialog"></dialog>
<script>
//---------------------------------------------------------------------
//
// QR Code Generator for JavaScript
//
// Copyright (c) 2009 Kazuhiko Arase
//
// URL: http://www.d-project.com/
//
// Licensed under the MIT license:
//  http://www.opensource.org/licenses/mit-license.php
//
// The word 'QR Code' is registered trademark of
// DENSO WAVE INCORPORATED
//  http://www.denso-wave.com/qrcode/faqpatent-e.html
//
//---------------------------------------------------------------------

var qrcode = function() {

  //---------------------------------------------------------------------
  // qrcode
  //---------------------------------------------------------------------

  /**
   * qrcode
   * @param typeNumber 1 to 40
   * @param errorCorrectionLevel 'L','M','Q','H'
   */
  var qrcode = function(typeNumber, errorCorrectionLevel) {

    var PAD0 = 0xEC;
    var PAD1 = 0x11;

    var _typeNumber = typeNumber;
    var _errorCorrectionLevel = QRErrorCorrectionLevel[errorCorrectionLevel];
    var _modules = null;
    var _moduleCount = 0;
    var _dataCache = null;
    var _dataList = [];

    var _this = {};

    var makeImpl = function(test, maskPattern) {

      _moduleCount = _typeNumber * 4 + 17;
      _modules = function(moduleCount) {
        var modules = new Array(moduleCount);
        for (var row = 0; row < moduleCount; row += 1) {
          modules[row] = new Array(moduleCount);
          for (var col = 0; col < moduleCount; col += 1) {
            modules[row][col] = null;
          }
        }
        return modules;
      }(_moduleCount);

      setupPositionProbePattern(0, 0);
      setupPositionProbePattern(_moduleCount - 7, 0);
      setupPositionProbePattern(0, _moduleCount - 7);
      setupPositionAdjustPattern();
      setupTimingPattern();
      setupTypeInfo(test, maskPattern);

      if (_typeNumber >= 7) {
        setupTypeNumber(test);
      }

      if (_dataCache == null) {
        _dataCache = createData(_typeNumber, _errorCorrectionLevel, _dataList);
      }

      mapData(_dataCache, maskPattern);
    };

    var setupPositionProbePattern = function(row, col) {

      for (var r = -1; r <= 7; r += 1) {

        if (row + r <= -1 || _moduleCount <= row + r) continue;

        for (var c = -1; c <= 7; c += 1) {

          if (col + c <= -1 || _moduleCount <= col + c) continue;

          if ( (0 <= r && r <= 6 && (c == 0 || c == 6) )
              || (0 <= c && c <= 6 && (r == 0 || r == 6) )
              || (2 <= r && r <= 4 && 2 <= c && c <= 4) ) {
            _modules[row + r][col + c] = true;
          } else {
            _modules[row + r][col + c] = false;
          }
        }
      }
    };

    var getBestMaskPattern = function() {

      var minLostPoint = 0;
      var pattern = 0;

      for (var i = 0; i < 8; i += 1) {

        makeImpl(true, i);

        var lostPoint = QRUtil.getLostPoint(_this);

        if (i == 0 || minLostPoint > lostPoint) {
          minLostPoint = lostPoint;
          pattern = i;
        }
      }

      return pattern;
    };

    var setupTimingPattern = function() {

      for (var r = 8; r < _moduleCount - 8; r += 1) {
        if (_modules[r][6] != null) {
          continue;
        }
        _modules[r][6] = (r % 2 == 0);
      }

      for (var c = 8; c < _moduleCount - 8; c += 1) {
        if (_modules[6][c] != null) {
          continue;
        }
        _modules[6][c] = (c % 2 == 0);
      }
    };

    var setupPositionAdjustPattern = function() {

      var pos = QRUtil.getPatternPosition(_typeNumber);

      for (var i = 0; i < pos.length; i += 1) {

        for (var j = 0; j < pos.length; j += 1) {

          var row = pos[i];
          var col = pos[j];

          if (_modules[row][col] != null) {
            continue;
          }

          for (var r = -2; r <= 2; r += 1) {

            for (var c = -2; c <= 2; c += 1) {

              if (r == -2 || r == 2 || c == -2 || c == 2
                  || (r == 0 && c == 0) ) {
                _modules[row + r][col + c] = true;
              } else {
                _modules[row + r][col + c] = false;
              }
            }
          }
        }
      }
    };

    var setupTypeNumber = function(test) {

      var bits = QRUtil.getBCHTypeNumber(_typeNumber);

      for (var i = 0; i < 18; i += 1) {
        var mod = (!test && ( (bits >> i) & 1) == 1);
        _modules[Math.floor(i / 3)][i % 3 + _moduleCount - 8 - 3] = mod;
      }

      for (var i = 0; i < 18; i += 1) {
        var mod = (!test && ( (bits >> i) & 1) == 1);
        _modules[i % 3 + _moduleCount - 8 - 3][Math.floor(i / 3)] = mod;
      }
    };

    var setupTypeInfo = function(test, maskPattern) {

      var data = (_errorCorrectionLevel << 3) | maskPattern;
      var bits = QRUtil.getBCHTypeInfo(data);

      // vertical
      for (var i = 0; i < 15; i += 1) {

        var mod = (!test && ( (bits >> i) & 1) == 1);

        if (i < 6) {
          _modules[i][8] = mod;
        } else if (i < 8) {
          _modules[i + 1][8] = mod;
        } else {
          _modules[_moduleCount - 15 + i][8] = mod;
        }
      }

      // horizontal
      for (var i = 0; i < 15; i += 1) {

        var mod = (!test && ( (bits >> i) & 1) == 1);

        if (i < 8) {
          _modules[8][_moduleCount - i - 1] = mod;
        } else if (i < 9) {
          _modules[8][15 - i - 1 + 1] = mod;
        } else {
          _modules[8][15 - i - 1] = mod;
        }
      }

      // fixed module
      _modules[_moduleCount - 8][8] = (!test);
    };

    var mapData = function(data, maskPattern) {

      var inc = -1;
      var row = _moduleCount - 1;
      var bitIndex = 7;
      var byteIndex = 0;
      var maskFunc = QRUtil.getMaskFunction(maskPattern);

      for (var col = _moduleCount - 1; col > 0; col -= 2) {

        if (col == 6) col -= 1;

        while (true) {

          for (var c = 0; c < 2; c += 1) {

            if (_modules[row][col - c] == null) {

              var dark = false;

              if (byteIndex < data.length) {
                dark = ( ( (data[byteIndex] >>> bitIndex) & 1) == 1);
              }

              var mask = maskFunc(row, col - c);

              if (mask) {
                dark = !dark;
              }

              _modules[row][col - c] = dark;
              bitIndex -= 1;

              if (bitIndex == -1) {
                byteIndex += 1;
                bitIndex = 7;
              }
            }
          }

          row += inc;

          if (row < 0 || _moduleCount <= row) {
            row -= inc;
            inc = -inc;
            break;
          }
        }
      }
    };

    var createBytes = function(buffer, rsBlocks) {

      var offset = 0;

      var maxDcCount = 0;
      var maxEcCount = 0;

      var dcdata = new Array(rsBlocks.length);
      var ecdata = new Array(rsBlocks.length);

      for (var r = 0; r < rsBlocks.length; r += 1) {

        var dcCount = rsBlocks[r].dataCount;
        var ecCount = rsBlocks[r].totalCount - dcCount;

        maxDcCount = Math.max(maxDcCount, dcCount);
        maxEcCount = Math.max(maxEcCount, ecCount);

        dcdata[r] = new Array(dcCount);

        for (var i = 0; i < dcdata[r].length; i += 1) {
          dcdata[r][i] = 0xff & buffer.getBuffer()[i + offset];
        }
        offset += dcCount;

        var rsPoly = QRUtil.getErrorCorrectPolynomial(ecCount);
        var rawPoly = qrPolynomial(dcdata[r], rsPoly.getLength() - 1);

        var modPoly = rawPoly.mod(rsPoly);
        ecdata[r] = new Array(rsPoly.getLength() - 1);
        for (var i = 0; i < ecdata[r].length; i += 1) {
          var modIndex = i + modPoly.getLength() - ecdata[r].length;
          ecdata[r][i] = (modIndex >= 0)? modPoly.getAt(modIndex) : 0;
        }
      }

      var totalCodeCount = 0;
      for (var i = 0; i < rsBlocks.length; i += 1) {
        totalCodeCount += rsBlocks[i].totalCount;
      }

      var data = new Array(totalCodeCount);
      var index = 0;

      for (var i = 0; i < maxDcCount; i += 1) {
        for (var r = 0; r < rsBlocks.length; r += 1) {
          if (i < dcdata[r].length) {
            data[index] = dcdata[r][i];
            index += 1;
          }
        }
      }

      for (var i = 0; i < maxEcCount; i += 1) {
        for (var r = 0; r < rsBlocks.length; r += 1) {
          if (i < ecdata[r].length) {
            data[index] = ecdata[r][i];
            index += 1;
          }
        }
      }

      return data;
    };

    var createData = function(typeNumber, errorCorrectionLevel, dataList) {

      var rsBlocks = QRRSBlock.getRSBlocks(typeNumber, errorCorrectionLevel);

      var buffer = qrBitBuffer();

      for (var i = 0; i < dataList.length; i += 1) {
        var data = dataList[i];
        buffer.put(data.getMode(), 4);
        buffer.put(data.getLength(), QRUtil.getLengthInBits(data.getMode(), typeNumber) );
        data.write(buffer);
      }

      // calc num max data.
      var totalDataCount = 0;
      for (var i = 0; i < rsBlocks.length; i += 1) {
        totalDataCount += rsBlocks[i].dataCount;
      }

      if (buffer.getLengthInBits() > totalDataCount * 8) {
        throw 'code length overflow. ('
          + buffer.getLengthInBits()
          + '>'
          + totalDataCount * 8
          + ')';
      }

      // end code
      if (buffer.getLengthInBits() + 4 <= totalDataCount * 8) {
        buffer.put(0, 4);
      }

      // padding
      while (buffer.getLengthInBits() % 8 != 0) {
        buffer.putBit(false);
      }

      // padding
      while (true) {

        if (buffer.getLengthInBits() >= totalDataCount * 8) {
          break;
        }
        buffer.put(PAD0, 8);

        if (buffer.getLengthInBits() >= totalDataCount * 8) {
          break;
        }
        buffer.put(PAD1, 8);
      }

      return createBytes(buffer, rsBlocks);
    };

    _this.addData = function(data, mode) {

      mode = mode || 'Byte';

      var newData = null;

      switch(mode) {
      case 'Numeric' :
        newData = qrNumber(data);
        break;
      case 'Alphanumeric' :
        newData = qrAlphaNum(data);
        break;
      case 'Byte' :
        newData = qr8BitByte(data);
        break;
      case 'Kanji' :
        newData = qrKanji(data);
        break;
      default :
        throw 'mode:' + mode;
      }

      _dataList.push(newData);
      _dataCache = null;
    };

    _this.isDark = function(row, col) {
      if (row < 0 || _moduleCount <= row || col < 0 || _moduleCount <= col) {
        throw row + ',' + col;
      }
      return _modules[row][col];
    };

    _this.getModuleCount = function() {
      return _moduleCount;
    };

    _this.make = function() {
      if (_typeNumber < 1) {
        var typeNumber = 1;

        for (; typeNumber < 40; typeNumber++) {
          var rsBlocks = QRRSBlock.getRSBlocks(typeNumber, _errorCorrectionLevel);
          var buffer = qrBitBuffer();

          for (var i = 0; i < _dataList.length; i++) {
            var data = _dataList[i];
            buffer.put(data.getMode(), 4);
            buffer.put(data.getLength(), QRUtil.getLengthInBits(data.getMode(), typeNumber) );
            data.write(buffer);
          }

          var totalDataCount = 0;
          for (var i = 0; i < rsBlocks.length; i++) {
            totalDataCount += rsBlocks[i].dataCount;
          }

          if (buffer.getLengthInBits() <= totalDataCount * 8) {
            break;
          }
        }

        _typeNumber = typeNumber;
      }

      makeImpl(false, getBestMaskPattern() );
    };

    _this.createTableTag = function(cellSize, margin) {

      cellSize = cellSize || 2;
      margin = (typeof margin == 'undefined')? cellSize * 4 : margin;

      var qrHtml = '';

      qrHtml += '<table style="';
      qrHtml += ' border-width: 0px; border-style: none;';
      qrHtml += ' border-collapse: collapse;';
      qrHtml += ' padding: 0px; margin: ' + margin + 'px;';
      qrHtml += '">';
      qrHtml += '<tbody>';

      for (var r = 0; r < _this.getModuleCount(); r += 1) {

        qrHtml += '<tr>';

        for (var c = 0; c < _this.getModuleCount(); c += 1) {
          qrHtml += '<td style="';
          qrHtml += ' border-width: 0px; border-style: none;';
          qrHtml += ' border-collapse: collapse;';
          qrHtml += ' padding: 0px; margin: 0px;';
          qrHtml += ' width: ' + cellSize + 'px;';
          qrHtml += ' height: ' + cellSize + 'px;';
          qrHtml += ' background-color: ';
          qrHtml += _this.isDark(r, c)? '#000000' : '#ffffff';
          qrHtml += ';';
          qrHtml += '"/>';
        }

        qrHtml += '</tr>';
      }

      qrHtml += '</tbody>';
      qrHtml += '</table>';

      return qrHtml;
    };

    _this.createSvgTag = function(cellSize, margin, alt, title) {

      var opts = {};
      if (typeof arguments[0] == 'object') {
        // Called by options.
        opts = arguments[0];
        // overwrite cellSize and margin.
        cellSize = opts.cellSize;
        margin = opts.margin;
        alt = opts.alt;
        title = opts.title;
      }

      cellSize = cellSize || 2;
      margin = (typeof margin == 'undefined')? cellSize * 4 : margin;

      // Compose alt property surrogate
      alt = (typeof alt === 'string') ? {text: alt} : alt || {};
      alt.text = alt.text || null;
      alt.id = (alt.text) ? alt.id || 'qrcode-description' : null;

      // Compose title property surrogate
      title = (typeof title === 'string') ? {text: title} : title || {};
      title.text = title.text || null;
      title.id = (title.text) ? title.id || 'qrcode-title' : null;

      var size = _this.getModuleCount() * cellSize + margin * 2;
      var c, mc, r, mr, qrSvg='', rect;

      rect = 'l' + cellSize + ',0 0,' + cellSize +
        ' -' + cellSize + ',0 0,-' + cellSize + 'z ';

      qrSvg += '<svg version="1.1" xmlns="http://www.w3.org/2000/svg"';
      qrSvg += !opts.scalable ? ' width="' + size + 'px" height="' + size + 'px"' : '';
      qrSvg += ' viewBox="0 0 ' + size + ' ' + size + '" ';
      qrSvg += ' preserveAspectRatio="xMinYMin meet"';
      qrSvg += (title.text || alt.text) ? ' role="img" aria-labelledby="' +
          escapeXml([title.id, alt.id].join(' ').trim() ) + '"' : '';
      qrSvg += '>';
      qrSvg += (title.text) ? '<title id="' + escapeXml(title.id) + '">' +
          escapeXml(title.text) + '</title>' : '';
      qrSvg += (alt.text) ? '<description id="' + escapeXml(alt.id) + '">' +
          escapeXml(alt.text) + '</description>' : '';
      qrSvg += '<rect width="100%" height="100%" fill="white" cx="0" cy="0"/>';
      qrSvg += '<path d="';

      for (r = 0; r < _this.getModuleCount(); r += 1) {
        mr = r * cellSize + margin;
        for (c = 0; c < _this.getModuleCount(); c += 1) {
          if (_this.isDark(r, c) ) {
            mc = c*cellSize+margin;
            qrSvg += 'M' + mc + ',' + mr + rect;
          }
        }
      }

      qrSvg += '" stroke="transparent" fill="black"/>';
      qrSvg += '</svg>';

      return qrSvg;
    };

    _this.createDataURL = function(cellSize, margin) {

      cellSize = cellSize || 2;
      margin = (typeof margin == 'undefined')? cellSize * 4 : margin;

      var size = _this.getModuleCount() * cellSize + margin * 2;
      var min = margin;
      var max = size - margin;

      return createDataURL(size, size, function(x, y) {
        if (min <= x && x < max && min <= y && y < max) {
          var c = Math.floor( (x - min) / cellSize);
          var r = Math.floor( (y - min) / cellSize);
          return _this.isDark(r, c)? 0 : 1;
        } else {
          return 1;
        }
      } );
    };

    _this.createImgTag = function(cellSize, margin, alt) {

      cellSize = cellSize || 2;
      margin = (typeof margin == 'undefined')? cellSize * 4 : margin;

      var size = _this.getModuleCount() * cellSize + margin * 2;

      var img = '';
      img += '<img';
      img += '\u0020src="';
      img += _this.createDataURL(cellSize, margin);
      img += '"';
      img += '\u0020width="';
      img += size;
      img += '"';
      img += '\u0020height="';
      img += size;
      img += '"';
      if (alt) {
        img += '\u0020alt="';
        img += escapeXml(alt);
        img += '"';
      }
      img += '/>';

      return img;
    };

    var escapeXml = function(s) {
      var escaped = '';
      for (var i = 0; i < s.length; i += 1) {
        var c = s.charAt(i);
        switch(c) {
        case '<': escaped += '&lt;'; break;
        case '>': escaped += '&gt;'; break;
        case '&': escaped += '&amp;'; break;
        case '"': escaped += '&quot;'; break;
        default : escaped += c; break;
        }
      }
      return escaped;
    };

    var _createHalfASCII = function(margin) {
      var cellSize = 1;
      margin = (typeof margin == 'undefined')? cellSize * 2 : margin;

      var size = _this.getModuleCount() * cellSize + margin * 2;
      var min = margin;
      var max = size - margin;

      var y, x, r1, r2, p;

      var blocks = {
        '██': '█',
        '█ ': '▀',
        ' █': '▄',
        '  ': ' '
      };

      var blocksLastLineNoMargin = {
        '██': '▀',
        '█ ': '▀',
        ' █': ' ',
        '  ': ' '
      };

      var ascii = '';
      for (y = 0; y < size; y += 2) {
        r1 = Math.floor((y - min) / cellSize);
        r2 = Math.floor((y + 1 - min) / cellSize);
        for (x = 0; x < size; x += 1) {
          p = '█';

          if (min <= x && x < max && min <= y && y < max && _this.isDark(r1, Math.floor((x - min) / cellSize))) {
            p = ' ';
          }

          if (min <= x && x < max && min <= y+1 && y+1 < max && _this.isDark(r2, Math.floor((x - min) / cellSize))) {
            p += ' ';
          }
          else {
            p += '█';
          }

          // Output 2 characters per pixel, to create full square. 1 character per pixels gives only half width of square.
          ascii += (margin < 1 && y+1 >= max) ? blocksLastLineNoMargin[p] : blocks[p];
        }

        ascii += '\n';
      }

      if (size % 2 && margin > 0) {
        return ascii.substring(0, ascii.length - size - 1) + Array(size+1).join('▀');
      }

      return ascii.substring(0, ascii.length-1);
    };

    _this.createASCII = function(cellSize, margin) {
      cellSize = cellSize || 1;

      if (cellSize < 2) {
        return _createHalfASCII(margin);
      }

      cellSize -= 1;
      margin = (typeof margin == 'undefined')? cellSize * 2 : margin;

      var size = _this.getModuleCount() * cellSize + margin * 2;
      var min = margin;
      var max = size - margin;

      var y, x, r, p;

      var white = Array(cellSize+1).join('██');
      var black = Array(cellSize+1).join('  ');

      var ascii = '';
      var line = '';
      for (y = 0; y < size; y += 1) {
        r = Math.floor( (y - min) / cellSize);
        line = '';
        for (x = 0; x < size; x += 1) {
          p = 1;

          if (min <= x && x < max && min <= y && y < max && _this.isDark(r, Math.floor((x - min) / cellSize))) {
            p = 0;
          }

          // Output 2 characters per pixel, to create full square. 1 character per pixels gives only half width of square.
          line += p ? white : black;
        }

        for (r = 0; r < cellSize; r += 1) {
          ascii += line + '\n';
        }
      }

      return ascii.substring(0, ascii.length-1);
    };

    _this.renderTo2dContext = function(context, cellSize) {
      cellSize = cellSize || 2;
      var length = _this.getModuleCount();
      for (var row = 0; row < length; row++) {
        for (var col = 0; col < length; col++) {
          context.fillStyle = _this.isDark(row, col) ? 'black' : 'white';
          context.fillRect(col * cellSize, row * cellSize, cellSize, cellSize);
        }
      }
    }

    return _this;
  };

  //---------------------------------------------------------------------
  // qrcode.stringToBytes
  //---------------------------------------------------------------------

  qrcode.stringToBytesFuncs = {
    'default' : function(s) {
      var bytes = [];
      for (var i = 0; i < s.length; i += 1) {
        var c = s.charCodeAt(i);
        bytes.push(c & 0xff);
      }
      return bytes;
    }
  };

  qrcode.stringToBytes = qrcode.stringToBytesFuncs['default'];

  //---------------------------------------------------------------------
  // qrcode.createStringToBytes
  //---------------------------------------------------------------------

  /**
   * @param unicodeData base64 string of byte array.
   * [16bit Unicode],[16bit Bytes], ...
   * @param numChars
   */
  qrcode.createStringToBytes = function(unicodeData, numChars) {

    // create conversion map.

    var unicodeMap = function() {

      var bin = base64DecodeInputStream(unicodeData);
      var read = function() {
        var b = bin.read();
        if (b == -1) throw 'eof';
        return b;
      };

      var count = 0;
      var unicodeMap = {};
      while (true) {
        var b0 = bin.read();
        if (b0 == -1) break;
        var b1 = read();
        var b2 = read();
        var b3 = read();
        var k = String.fromCharCode( (b0 << 8) | b1);
        var v = (b2 << 8) | b3;
        unicodeMap[k] = v;
        count += 1;
      }
      if (count != numChars) {
        throw count + ' != ' + numChars;
      }

      return unicodeMap;
    }();

    var unknownChar = '?'.charCodeAt(0);

    return function(s) {
      var bytes = [];
      for (var i = 0; i < s.length; i += 1) {
        var c = s.charCodeAt(i);
        if (c < 128) {
          bytes.push(c);
        } else {
          var b = unicodeMap[s.charAt(i)];
          if (typeof b == 'number') {
            if ( (b & 0xff) == b) {
              // 1byte
              bytes.push(b);
            } else {
              // 2bytes
              bytes.push(b >>> 8);
              bytes.push(b & 0xff);
            }
          } else {
            bytes.push(unknownChar);
          }
        }
      }
      return bytes;
    };
  };

  //---------------------------------------------------------------------
  // QRMode
  //---------------------------------------------------------------------

  var QRMode = {
    MODE_NUMBER :    1 << 0,
    MODE_ALPHA_NUM : 1 << 1,
    MODE_8BIT_BYTE : 1 << 2,
    MODE_KANJI :     1 << 3
  };

  //---------------------------------------------------------------------
  // QRErrorCorrectionLevel
  //---------------------------------------------------------------------

  var QRErrorCorrectionLevel = {
    L : 1,
    M : 0,
    Q : 3,
    H : 2
  };

  //---------------------------------------------------------------------
  // QRMaskPattern
  //---------------------------------------------------------------------

  var QRMaskPattern = {
    PATTERN000 : 0,
    PATTERN001 : 1,
    PATTERN010 : 2,
    PATTERN011 : 3,
    PATTERN100 : 4,
    PATTERN101 : 5,
    PATTERN110 : 6,
    PATTERN111 : 7
  };

  //---------------------------------------------------------------------
  // QRUtil
  //---------------------------------------------------------------------

  var QRUtil = function() {

    var PATTERN_POSITION_TABLE = [
      [],
      [6, 18],
      [6, 22],
      [6, 26],
      [6, 30],
      [6, 34],
      [6, 22, 38],
      [6, 24, 42],
      [6, 26, 46],
      [6, 28, 50],
      [6, 30, 54],
      [6, 32, 58],
      [6, 34, 62],
      [6, 26, 46, 66],
      [6, 26, 48, 70],
      [6, 26, 50, 74],
      [6, 30, 54, 78],
      [6, 30, 56, 82],
      [6, 30, 58, 86],
      [6, 34, 62, 90],
      [6, 28, 50, 72, 94],
      [6, 26, 50, 74, 98],
      [6, 30, 54, 78, 102],
      [6, 28, 54, 80, 106],
      [6, 32, 58, 84, 110],
      [6, 30, 58, 86, 114],
      [6, 34, 62, 90, 118],
      [6, 26, 50, 74, 98, 122],
      [6, 30, 54, 78, 102, 126],
      [6, 26, 52, 78, 104, 130],
      [6, 30, 56, 82, 108, 134],
      [6, 34, 60, 86, 112, 138],
      [6, 30, 58, 86, 114, 142],
      [6, 34, 62, 90, 118, 146],
      [6, 30, 54, 78, 102, 126, 150],
      [6, 24, 50, 76, 102, 128, 154],
      [6, 28, 54, 80, 106, 132, 158],
      [6, 32, 58, 84, 110, 136, 162],
      [6, 26, 54, 82, 110, 138, 166],
      [6, 30, 58, 86, 114, 142, 170]
    ];
    var G15 = (1 << 10) | (1 << 8) | (1 << 5) | (1 << 4) | (1 << 2) | (1 << 1) | (1 << 0);
    var G18 = (1 << 12) | (1 << 11) | (1 << 10) | (1 << 9) | (1 << 8) | (1 << 5) | (1 << 2) | (1 << 0);
    var G15_MASK = (1 << 14) | (1 << 12) | (1 << 10) | (1 << 4) | (1 << 1);

    var _this = {};

    var getBCHDigit = function(data) {
      var digit = 0;
      while (data != 0) {
        digit += 1;
        data >>>= 1;
      }
      return digit;
    };

    _this.getBCHTypeInfo = function(data) {
      var d = data << 10;
      while (getBCHDigit(d) - getBCHDigit(G15) >= 0) {
        d ^= (G15 << (getBCHDigit(d) - getBCHDigit(G15) ) );
      }
      return ( (data << 10) | d) ^ G15_MASK;
    };

    _this.getBCHTypeNumber = function(data) {
      var d = data << 12;
      while (getBCHDigit(d) - getBCHDigit(G18) >= 0) {
        d ^= (G18 << (getBCHDigit(d) - getBCHDigit(G18) ) );
      }
      return (data << 12) | d;
    };

    _this.getPatternPosition = function(typeNumber) {
      return PATTERN_POSITION_TABLE[typeNumber - 1];
    };

    _this.getMaskFunction = function(maskPattern) {

      switch (maskPattern) {

      case QRMaskPattern.PATTERN000 :
        return function(i, j) { return (i + j) % 2 == 0; };
      case QRMaskPattern.PATTERN001 :
        return function(i, j) { return i % 2 == 0; };
      case QRMaskPattern.PATTERN010 :
        return function(i, j) { return j % 3 == 0; };
      case QRMaskPattern.PATTERN011 :
        return function(i, j) { return (i + j) % 3 == 0; };
      case QRMaskPattern.PATTERN100 :
        return function(i, j) { return (Math.floor(i / 2) + Math.floor(j / 3) ) % 2 == 0; };
      case QRMaskPattern.PATTERN101 :
        return function(i, j) { return (i * j) % 2 + (i * j) % 3 == 0; };
      case QRMaskPattern.PATTERN110 :
        return function(i, j) { return ( (i * j) % 2 + (i * j) % 3) % 2 == 0; };
      case QRMaskPattern.PATTERN111 :
        return function(i, j) { return ( (i * j) % 3 + (i + j) % 2) % 2 == 0; };

      default :
        throw 'bad maskPattern:' + maskPattern;
      }
    };

    _this.getErrorCorrectPolynomial = function(errorCorrectLength) {
      var a = qrPolynomial([1], 0);
      for (var i = 0; i < errorCorrectLength; i += 1) {
        a = a.multiply(qrPolynomial([1, QRMath.gexp(i)], 0) );
      }
      return a;
    };

    _this.getLengthInBits = function(mode, type) {

      if (1 <= type && type < 10) {

        // 1 - 9

        switch(mode) {
        case QRMode.MODE_NUMBER    : return 10;
        case QRMode.MODE_ALPHA_NUM : return 9;
        case QRMode.MODE_8BIT_BYTE : return 8;
        case QRMode.MODE_KANJI     : return 8;
        default :
          throw 'mode:' + mode;
        }

      } else if (type < 27) {

        // 10 - 26

        switch(mode) {
        case QRMode.MODE_NUMBER    : return 12;
        case QRMode.MODE_ALPHA_NUM : return 11;
        case QRMode.MODE_8BIT_BYTE : return 16;
        case QRMode.MODE_KANJI     : return 10;
        default :
          throw 'mode:' + mode;
        }

      } else if (type < 41) {

        // 27 - 40

        switch(mode) {
        case QRMode.MODE_NUMBER    : return 14;
        case QRMode.MODE_ALPHA_NUM : return 13;
        case QRMode.MODE_8BIT_BYTE : return 16;
        case QRMode.MODE_KANJI     : return 12;
        default :
          throw 'mode:' + mode;
        }

      } else {
        throw 'type:' + type;
      }
    };

    _this.getLostPoint = function(qrcode) {

      var moduleCount = qrcode.getModuleCount();

      var lostPoint = 0;

      // LEVEL1

      for (var row = 0; row < moduleCount; row += 1) {
        for (var col = 0; col < moduleCount; col += 1) {

          var sameCount = 0;
          var dark = qrcode.isDark(row, col);

          for (var r = -1; r <= 1; r += 1) {

            if (row + r < 0 || moduleCount <= row + r) {
              continue;
            }

            for (var c = -1; c <= 1; c += 1) {

              if (col + c < 0 || moduleCount <= col + c) {
                continue;
              }

              if (r == 0 && c == 0) {
                continue;
              }

              if (dark == qrcode.isDark(row + r, col + c) ) {
                sameCount += 1;
              }
            }
          }

          if (sameCount > 5) {
            lostPoint += (3 + sameCount - 5);
          }
        }
      };

      // LEVEL2

      for (var row = 0; row < moduleCount - 1; row += 1) {
        for (var col = 0; col < moduleCount - 1; col += 1) {
          var count = 0;
          if (qrcode.isDark(row, col) ) count += 1;
          if (qrcode.isDark(row + 1, col) ) count += 1;
          if (qrcode.isDark(row, col + 1) ) count += 1;
          if (qrcode.isDark(row + 1, col + 1) ) count += 1;
          if (count == 0 || count == 4) {
            lostPoint += 3;
          }
        }
      }

      // LEVEL3

      for (var row = 0; row < moduleCount; row += 1) {
        for (var col = 0; col < moduleCount - 6; col += 1) {
          if (qrcode.isDark(row, col)
              && !qrcode.isDark(row, col + 1)
              &&  qrcode.isDark(row, col + 2)
              &&  qrcode.isDark(row, col + 3)
              &&  qrcode.isDark(row, col + 4)
              && !qrcode.isDark(row, col + 5)
              &&  qrcode.isDark(row, col + 6) ) {
            lostPoint += 40;
          }
        }
      }

      for (var col = 0; col < moduleCount; col += 1) {
        for (var row = 0; row < moduleCount - 6; row += 1) {
          if (qrcode.isDark(row, col)
              && !qrcode.isDark(row + 1, col)
              &&  qrcode.isDark(row + 2, col)
              &&  qrcode.isDark(row + 3, col)
              &&  qrcode.isDark(row + 4, col)
              && !qrcode.isDark(row + 5, col)
              &&  qrcode.isDark(row + 6, col) ) {
            lostPoint += 40;
          }
        }
      }

      // LEVEL4

      var darkCount = 0;

      for (var col = 0; col < moduleCount; col += 1) {
        for (var row = 0; row < moduleCount; row += 1) {
          if (qrcode.isDark(row, col) ) {
            darkCount += 1;
          }
        }
      }

      var ratio = Math.abs(100 * darkCount / moduleCount / moduleCount - 50) / 5;
      lostPoint += ratio * 10;

      return lostPoint;
    };

    return _this;
  }();

  //---------------------------------------------------------------------
  // QRMath
  //---------------------------------------------------------------------

  var QRMath = function() {

    var EXP_TABLE = new Array(256);
    var LOG_TABLE = new Array(256);

    // initialize tables
    for (var i = 0; i < 8; i += 1) {
      EXP_TABLE[i] = 1 << i;
    }
    for (var i = 8; i < 256; i += 1) {
      EXP_TABLE[i] = EXP_TABLE[i - 4]
        ^ EXP_TABLE[i - 5]
        ^ EXP_TABLE[i - 6]
        ^ EXP_TABLE[i - 8];
    }
    for (var i = 0; i < 255; i += 1) {
      LOG_TABLE[EXP_TABLE[i] ] = i;
    }

    var _this = {};

    _this.glog = function(n) {

      if (n < 1) {
        throw 'glog(' + n + ')';
      }

      return LOG_TABLE[n];
    };

    _this.gexp = function(n) {

      while (n < 0) {
        n += 255;
      }

      while (n >= 256) {
        n -= 255;
      }

      return EXP_TABLE[n];
    };

    return _this;
  }();

  //---------------------------------------------------------------------
  // qrPolynomial
  //---------------------------------------------------------------------

  function qrPolynomial(num, shift) {

    if (typeof num.length == 'undefined') {
      throw num.length + '/' + shift;
    }

    var _num = function() {
      var offset = 0;
      while (offset < num.length && num[offset] == 0) {
        offset += 1;
      }
      var _num = new Array(num.length - offset + shift);
      for (var i = 0; i < num.length - offset; i += 1) {
        _num[i] = num[i + offset];
      }
      return _num;
    }();

    var _this = {};

    _this.getAt = function(index) {
      return _num[index];
    };

    _this.getLength = function() {
      return _num.length;
    };

    _this.multiply = function(e) {

      var num = new Array(_this.getLength() + e.getLength() - 1);

      for (var i = 0; i < _this.getLength(); i += 1) {
        for (var j = 0; j < e.getLength(); j += 1) {
          num[i + j] ^= QRMath.gexp(QRMath.glog(_this.getAt(i) ) + QRMath.glog(e.getAt(j) ) );
        }
      }

      return qrPolynomial(num, 0);
    };

    _this.mod = function(e) {

      if (_this.getLength() - e.getLength() < 0) {
        return _this;
      }

      var ratio = QRMath.glog(_this.getAt(0) ) - QRMath.glog(e.getAt(0) );

      var num = new Array(_this.getLength() );
      for (var i = 0; i < _this.getLength(); i += 1) {
        num[i] = _this.getAt(i);
      }

      for (var i = 0; i < e.getLength(); i += 1) {
        num[i] ^= QRMath.gexp(QRMath.glog(e.getAt(i) ) + ratio);
      }

      // recursive call
      return qrPolynomial(num, 0).mod(e);
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // QRRSBlock
  //---------------------------------------------------------------------

  var QRRSBlock = function() {

    var RS_BLOCK_TABLE = [

      // L
      // M
      // Q
      // H

      // 1
      [1, 26, 19],
      [1, 26, 16],
      [1, 26, 13],
      [1, 26, 9],

      // 2
      [1, 44, 34],
      [1, 44, 28],
      [1, 44, 22],
      [1, 44, 16],

      // 3
      [1, 70, 55],
      [1, 70, 44],
      [2, 35, 17],
      [2, 35, 13],

      // 4
      [1, 100, 80],
      [2, 50, 32],
      [2, 50, 24],
      [4, 25, 9],

      // 5
      [1, 134, 108],
      [2, 67, 43],
      [2, 33, 15, 2, 34, 16],
      [2, 33, 11, 2, 34, 12],

      // 6
      [2, 86, 68],
      [4, 43, 27],
      [4, 43, 19],
      [4, 43, 15],

      // 7
      [2, 98, 78],
      [4, 49, 31],
      [2, 32, 14, 4, 33, 15],
      [4, 39, 13, 1, 40, 14],

      // 8
      [2, 121, 97],
      [2, 60, 38, 2, 61, 39],
      [4, 40, 18, 2, 41, 19],
      [4, 40, 14, 2, 41, 15],

      // 9
      [2, 146, 116],
      [3, 58, 36, 2, 59, 37],
      [4, 36, 16, 4, 37, 17],
      [4, 36, 12, 4, 37, 13],

      // 10
      [2, 86, 68, 2, 87, 69],
      [4, 69, 43, 1, 70, 44],
      [6, 43, 19, 2, 44, 20],
      [6, 43, 15, 2, 44, 16],

      // 11
      [4, 101, 81],
      [1, 80, 50, 4, 81, 51],
      [4, 50, 22, 4, 51, 23],
      [3, 36, 12, 8, 37, 13],

      // 12
      [2, 116, 92, 2, 117, 93],
      [6, 58, 36, 2, 59, 37],
      [4, 46, 20, 6, 47, 21],
      [7, 42, 14, 4, 43, 15],

      // 13
      [4, 133, 107],
      [8, 59, 37, 1, 60, 38],
      [8, 44, 20, 4, 45, 21],
      [12, 33, 11, 4, 34, 12],

      // 14
      [3, 145, 115, 1, 146, 116],
      [4, 64, 40, 5, 65, 41],
      [11, 36, 16, 5, 37, 17],
      [11, 36, 12, 5, 37, 13],

      // 15
      [5, 109, 87, 1, 110, 88],
      [5, 65, 41, 5, 66, 42],
      [5, 54, 24, 7, 55, 25],
      [11, 36, 12, 7, 37, 13],

      // 16
      [5, 122, 98, 1, 123, 99],
      [7, 73, 45, 3, 74, 46],
      [15, 43, 19, 2, 44, 20],
      [3, 45, 15, 13, 46, 16],

      // 17
      [1, 135, 107, 5, 136, 108],
      [10, 74, 46, 1, 75, 47],
      [1, 50, 22, 15, 51, 23],
      [2, 42, 14, 17, 43, 15],

      // 18
      [5, 150, 120, 1, 151, 121],
      [9, 69, 43, 4, 70, 44],
      [17, 50, 22, 1, 51, 23],
      [2, 42, 14, 19, 43, 15],

      // 19
      [3, 141, 113, 4, 142, 114],
      [3, 70, 44, 11, 71, 45],
      [17, 47, 21, 4, 48, 22],
      [9, 39, 13, 16, 40, 14],

      // 20
      [3, 135, 107, 5, 136, 108],
      [3, 67, 41, 13, 68, 42],
      [15, 54, 24, 5, 55, 25],
      [15, 43, 15, 10, 44, 16],

      // 21
      [4, 144, 116, 4, 145, 117],
      [17, 68, 42],
      [17, 50, 22, 6, 51, 23],
      [19, 46, 16, 6, 47, 17],

      // 22
      [2, 139, 111, 7, 140, 112],
      [17, 74, 46],
      [7, 54, 24, 16, 55, 25],
      [34, 37, 13],

      // 23
      [4, 151, 121, 5, 152, 122],
      [4, 75, 47, 14, 76, 48],
      [11, 54, 24, 14, 55, 25],
      [16, 45, 15, 14, 46, 16],

      // 24
      [6, 147, 117, 4, 148, 118],
      [6, 73, 45, 14, 74, 46],
      [11, 54, 24, 16, 55, 25],
      [30, 46, 16, 2, 47, 17],

      // 25
      [8, 132, 106, 4, 133, 107],
      [8, 75, 47, 13, 76, 48],
      [7, 54, 24, 22, 55, 25],
      [22, 45, 15, 13, 46, 16],

      // 26
      [10, 142, 114, 2, 143, 115],
      [19, 74, 46, 4, 75, 47],
      [28, 50, 22, 6, 51, 23],
      [33, 46, 16, 4, 47, 17],

      // 27
      [8, 152, 122, 4, 153, 123],
      [22, 73, 45, 3, 74, 46],
      [8, 53, 23, 26, 54, 24],
      [12, 45, 15, 28, 46, 16],

      // 28
      [3, 147, 117, 10, 148, 118],
      [3, 73, 45, 23, 74, 46],
      [4, 54, 24, 31, 55, 25],
      [11, 45, 15, 31, 46, 16],

      // 29
      [7, 146, 116, 7, 147, 117],
      [21, 73, 45, 7, 74, 46],
      [1, 53, 23, 37, 54, 24],
      [19, 45, 15, 26, 46, 16],

      // 30
      [5, 145, 115, 10, 146, 116],
      [19, 75, 47, 10, 76, 48],
      [15, 54, 24, 25, 55, 25],
      [23, 45, 15, 25, 46, 16],

      // 31
      [13, 145, 115, 3, 146, 116],
      [2, 74, 46, 29, 75, 47],
      [42, 54, 24, 1, 55, 25],
      [23, 45, 15, 28, 46, 16],

      // 32
      [17, 145, 115],
      [10, 74, 46, 23, 75, 47],
      [10, 54, 24, 35, 55, 25],
      [19, 45, 15, 35, 46, 16],

      // 33
      [17, 145, 115, 1, 146, 116],
      [14, 74, 46, 21, 75, 47],
      [29, 54, 24, 19, 55, 25],
      [11, 45, 15, 46, 46, 16],

      // 34
      [13, 145, 115, 6, 146, 116],
      [14, 74, 46, 23, 75, 47],
      [44, 54, 24, 7, 55, 25],
      [59, 46, 16, 1, 47, 17],

      // 35
      [12, 151, 121, 7, 152, 122],
      [12, 75, 47, 26, 76, 48],
      [39, 54, 24, 14, 55, 25],
      [22, 45, 15, 41, 46, 16],

      // 36
      [6, 151, 121, 14, 152, 122],
      [6, 75, 47, 34, 76, 48],
      [46, 54, 24, 10, 55, 25],
      [2, 45, 15, 64, 46, 16],

      // 37
      [17, 152, 122, 4, 153, 123],
      [29, 74, 46, 14, 75, 47],
      [49, 54, 24, 10, 55, 25],
      [24, 45, 15, 46, 46, 16],

      // 38
      [4, 152, 122, 18, 153, 123],
      [13, 74, 46, 32, 75, 47],
      [48, 54, 24, 14, 55, 25],
      [42, 45, 15, 32, 46, 16],

      // 39
      [20, 147, 117, 4, 148, 118],
      [40, 75, 47, 7, 76, 48],
      [43, 54, 24, 22, 55, 25],
      [10, 45, 15, 67, 46, 16],

      // 40
      [19, 148, 118, 6, 149, 119],
      [18, 75, 47, 31, 76, 48],
      [34, 54, 24, 34, 55, 25],
      [20, 45, 15, 61, 46, 16]
    ];

    var qrRSBlock = function(totalCount, dataCount) {
      var _this = {};
      _this.totalCount = totalCount;
      _this.dataCount = dataCount;
      return _this;
    };

    var _this = {};

    var getRsBlockTable = function(typeNumber, errorCorrectionLevel) {

      switch(errorCorrectionLevel) {
      case QRErrorCorrectionLevel.L :
        return RS_BLOCK_TABLE[(typeNumber - 1) * 4 + 0];
      case QRErrorCorrectionLevel.M :
        return RS_BLOCK_TABLE[(typeNumber - 1) * 4 + 1];
      case QRErrorCorrectionLevel.Q :
        return RS_BLOCK_TABLE[(typeNumber - 1) * 4 + 2];
      case QRErrorCorrectionLevel.H :
        return RS_BLOCK_TABLE[(typeNumber - 1) * 4 + 3];
      default :
        return undefined;
      }
    };

    _this.getRSBlocks = function(typeNumber, errorCorrectionLevel) {

      var rsBlock = getRsBlockTable(typeNumber, errorCorrectionLevel);

      if (typeof rsBlock == 'undefined') {
        throw 'bad rs block @ typeNumber:' + typeNumber +
            '/errorCorrectionLevel:' + errorCorrectionLevel;
      }

      var length = rsBlock.length / 3;

      var list = [];

      for (var i = 0; i < length; i += 1) {

        var count = rsBlock[i * 3 + 0];
        var totalCount = rsBlock[i * 3 + 1];
        var dataCount = rsBlock[i * 3 + 2];

        for (var j = 0; j < count; j += 1) {
          list.push(qrRSBlock(totalCount, dataCount) );
        }
      }

      return list;
    };

    return _this;
  }();

  //---------------------------------------------------------------------
  // qrBitBuffer
  //---------------------------------------------------------------------

  var qrBitBuffer = function() {

    var _buffer = [];
    var _length = 0;

    var _this = {};

    _this.getBuffer = function() {
      return _buffer;
    };

    _this.getAt = function(index) {
      var bufIndex = Math.floor(index / 8);
      return ( (_buffer[bufIndex] >>> (7 - index % 8) ) & 1) == 1;
    };

    _this.put = function(num, length) {
      for (var i = 0; i < length; i += 1) {
        _this.putBit( ( (num >>> (length - i - 1) ) & 1) == 1);
      }
    };

    _this.getLengthInBits = function() {
      return _length;
    };

    _this.putBit = function(bit) {

      var bufIndex = Math.floor(_length / 8);
      if (_buffer.length <= bufIndex) {
        _buffer.push(0);
      }

      if (bit) {
        _buffer[bufIndex] |= (0x80 >>> (_length % 8) );
      }

      _length += 1;
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // qrNumber
  //---------------------------------------------------------------------

  var qrNumber = function(data) {

    var _mode = QRMode.MODE_NUMBER;
    var _data = data;

    var _this = {};

    _this.getMode = function() {
      return _mode;
    };

    _this.getLength = function(buffer) {
      return _data.length;
    };

    _this.write = function(buffer) {

      var data = _data;

      var i = 0;

      while (i + 2 < data.length) {
        buffer.put(strToNum(data.substring(i, i + 3) ), 10);
        i += 3;
      }

      if (i < data.length) {
        if (data.length - i == 1) {
          buffer.put(strToNum(data.substring(i, i + 1) ), 4);
        } else if (data.length - i == 2) {
          buffer.put(strToNum(data.substring(i, i + 2) ), 7);
        }
      }
    };

    var strToNum = function(s) {
      var num = 0;
      for (var i = 0; i < s.length; i += 1) {
        num = num * 10 + chatToNum(s.charAt(i) );
      }
      return num;
    };

    var chatToNum = function(c) {
      if ('0' <= c && c <= '9') {
        return c.charCodeAt(0) - '0'.charCodeAt(0);
      }
      throw 'illegal char :' + c;
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // qrAlphaNum
  //---------------------------------------------------------------------

  var qrAlphaNum = function(data) {

    var _mode = QRMode.MODE_ALPHA_NUM;
    var _data = data;

    var _this = {};

    _this.getMode = function() {
      return _mode;
    };

    _this.getLength = function(buffer) {
      return _data.length;
    };

    _this.write = function(buffer) {

      var s = _data;

      var i = 0;

      while (i + 1 < s.length) {
        buffer.put(
          getCode(s.charAt(i) ) * 45 +
          getCode(s.charAt(i + 1) ), 11);
        i += 2;
      }

      if (i < s.length) {
        buffer.put(getCode(s.charAt(i) ), 6);
      }
    };

    var getCode = function(c) {

      if ('0' <= c && c <= '9') {
        return c.charCodeAt(0) - '0'.charCodeAt(0);
      } else if ('A' <= c && c <= 'Z') {
        return c.charCodeAt(0) - 'A'.charCodeAt(0) + 10;
      } else {
        switch (c) {
        case ' ' : return 36;
        case '$' : return 37;
        case '%' : return 38;
        case '*' : return 39;
        case '+' : return 40;
        case '-' : return 41;
        case '.' : return 42;
        case '/' : return 43;
        case ':' : return 44;
        default :
          throw 'illegal char :' + c;
        }
      }
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // qr8BitByte
  //---------------------------------------------------------------------

  var qr8BitByte = function(data) {

    var _mode = QRMode.MODE_8BIT_BYTE;
    var _data = data;
    var _bytes = qrcode.stringToBytes(data);

    var _this = {};

    _this.getMode = function() {
      return _mode;
    };

    _this.getLength = function(buffer) {
      return _bytes.length;
    };

    _this.write = function(buffer) {
      for (var i = 0; i < _bytes.length; i += 1) {
        buffer.put(_bytes[i], 8);
      }
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // qrKanji
  //---------------------------------------------------------------------

  var qrKanji = function(data) {

    var _mode = QRMode.MODE_KANJI;
    var _data = data;

    var stringToBytes = qrcode.stringToBytesFuncs['SJIS'];
    if (!stringToBytes) {
      throw 'sjis not supported.';
    }
    !function(c, code) {
      // self test for sjis support.
      var test = stringToBytes(c);
      if (test.length != 2 || ( (test[0] << 8) | test[1]) != code) {
        throw 'sjis not supported.';
      }
    }('\u53cb', 0x9746);

    var _bytes = stringToBytes(data);

    var _this = {};

    _this.getMode = function() {
      return _mode;
    };

    _this.getLength = function(buffer) {
      return ~~(_bytes.length / 2);
    };

    _this.write = function(buffer) {

      var data = _bytes;

      var i = 0;

      while (i + 1 < data.length) {

        var c = ( (0xff & data[i]) << 8) | (0xff & data[i + 1]);

        if (0x8140 <= c && c <= 0x9FFC) {
          c -= 0x8140;
        } else if (0xE040 <= c && c <= 0xEBBF) {
          c -= 0xC140;
        } else {
          throw 'illegal char at ' + (i + 1) + '/' + c;
        }

        c = ( (c >>> 8) & 0xff) * 0xC0 + (c & 0xff);

        buffer.put(c, 13);

        i += 2;
      }

      if (i < data.length) {
        throw 'illegal char at ' + (i + 1);
      }
    };

    return _this;
  };

  //=====================================================================
  // GIF Support etc.
  //

  //---------------------------------------------------------------------
  // byteArrayOutputStream
  //---------------------------------------------------------------------

  var byteArrayOutputStream = function() {

    var _bytes = [];

    var _this = {};

    _this.writeByte = function(b) {
      _bytes.push(b & 0xff);
    };

    _this.writeShort = function(i) {
      _this.writeByte(i);
      _this.writeByte(i >>> 8);
    };

    _this.writeBytes = function(b, off, len) {
      off = off || 0;
      len = len || b.length;
      for (var i = 0; i < len; i += 1) {
        _this.writeByte(b[i + off]);
      }
    };

    _this.writeString = function(s) {
      for (var i = 0; i < s.length; i += 1) {
        _this.writeByte(s.charCodeAt(i) );
      }
    };

    _this.toByteArray = function() {
      return _bytes;
    };

    _this.toString = function() {
      var s = '';
      s += '[';
      for (var i = 0; i < _bytes.length; i += 1) {
        if (i > 0) {
          s += ',';
        }
        s += _bytes[i];
      }
      s += ']';
      return s;
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // base64EncodeOutputStream
  //---------------------------------------------------------------------

  var base64EncodeOutputStream = function() {

    var _buffer = 0;
    var _buflen = 0;
    var _length = 0;
    var _base64 = '';

    var _this = {};

    var writeEncoded = function(b) {
      _base64 += String.fromCharCode(encode(b & 0x3f) );
    };

    var encode = function(n) {
      if (n < 0) {
        // error.
      } else if (n < 26) {
        return 0x41 + n;
      } else if (n < 52) {
        return 0x61 + (n - 26);
      } else if (n < 62) {
        return 0x30 + (n - 52);
      } else if (n == 62) {
        return 0x2b;
      } else if (n == 63) {
        return 0x2f;
      }
      throw 'n:' + n;
    };

    _this.writeByte = function(n) {

      _buffer = (_buffer << 8) | (n & 0xff);
      _buflen += 8;
      _length += 1;

      while (_buflen >= 6) {
        writeEncoded(_buffer >>> (_buflen - 6) );
        _buflen -= 6;
      }
    };

    _this.flush = function() {

      if (_buflen > 0) {
        writeEncoded(_buffer << (6 - _buflen) );
        _buffer = 0;
        _buflen = 0;
      }

      if (_length % 3 != 0) {
        // padding
        var padlen = 3 - _length % 3;
        for (var i = 0; i < padlen; i += 1) {
          _base64 += '=';
        }
      }
    };

    _this.toString = function() {
      return _base64;
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // base64DecodeInputStream
  //---------------------------------------------------------------------

  var base64DecodeInputStream = function(str) {

    var _str = str;
    var _pos = 0;
    var _buffer = 0;
    var _buflen = 0;

    var _this = {};

    _this.read = function() {

      while (_buflen < 8) {

        if (_pos >= _str.length) {
          if (_buflen == 0) {
            return -1;
          }
          throw 'unexpected end of file./' + _buflen;
        }

        var c = _str.charAt(_pos);
        _pos += 1;

        if (c == '=') {
          _buflen = 0;
          return -1;
        } else if (c.match(/^\s$/) ) {
          // ignore if whitespace.
          continue;
        }

        _buffer = (_buffer << 6) | decode(c.charCodeAt(0) );
        _buflen += 6;
      }

      var n = (_buffer >>> (_buflen - 8) ) & 0xff;
      _buflen -= 8;
      return n;
    };

    var decode = function(c) {
      if (0x41 <= c && c <= 0x5a) {
        return c - 0x41;
      } else if (0x61 <= c && c <= 0x7a) {
        return c - 0x61 + 26;
      } else if (0x30 <= c && c <= 0x39) {
        return c - 0x30 + 52;
      } else if (c == 0x2b) {
        return 62;
      } else if (c == 0x2f) {
        return 63;
      } else {
        throw 'c:' + c;
      }
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // gifImage (B/W)
  //---------------------------------------------------------------------

  var gifImage = function(width, height) {

    var _width = width;
    var _height = height;
    var _data = new Array(width * height);

    var _this = {};

    _this.setPixel = function(x, y, pixel) {
      _data[y * _width + x] = pixel;
    };

    _this.write = function(out) {

      //---------------------------------
      // GIF Signature

      out.writeString('GIF87a');

      //---------------------------------
      // Screen Descriptor

      out.writeShort(_width);
      out.writeShort(_height);

      out.writeByte(0x80); // 2bit
      out.writeByte(0);
      out.writeByte(0);

      //---------------------------------
      // Global Color Map

      // black
      out.writeByte(0x00);
      out.writeByte(0x00);
      out.writeByte(0x00);

      // white
      out.writeByte(0xff);
      out.writeByte(0xff);
      out.writeByte(0xff);

      //---------------------------------
      // Image Descriptor

      out.writeString(',');
      out.writeShort(0);
      out.writeShort(0);
      out.writeShort(_width);
      out.writeShort(_height);
      out.writeByte(0);

      //---------------------------------
      // Local Color Map

      //---------------------------------
      // Raster Data

      var lzwMinCodeSize = 2;
      var raster = getLZWRaster(lzwMinCodeSize);

      out.writeByte(lzwMinCodeSize);

      var offset = 0;

      while (raster.length - offset > 255) {
        out.writeByte(255);
        out.writeBytes(raster, offset, 255);
        offset += 255;
      }

      out.writeByte(raster.length - offset);
      out.writeBytes(raster, offset, raster.length - offset);
      out.writeByte(0x00);

      //---------------------------------
      // GIF Terminator
      out.writeString(';');
    };

    var bitOutputStream = function(out) {

      var _out = out;
      var _bitLength = 0;
      var _bitBuffer = 0;

      var _this = {};

      _this.write = function(data, length) {

        if ( (data >>> length) != 0) {
          throw 'length over';
        }

        while (_bitLength + length >= 8) {
          _out.writeByte(0xff & ( (data << _bitLength) | _bitBuffer) );
          length -= (8 - _bitLength);
          data >>>= (8 - _bitLength);
          _bitBuffer = 0;
          _bitLength = 0;
        }

        _bitBuffer = (data << _bitLength) | _bitBuffer;
        _bitLength = _bitLength + length;
      };

      _this.flush = function() {
        if (_bitLength > 0) {
          _out.writeByte(_bitBuffer);
        }
      };

      return _this;
    };

    var getLZWRaster = function(lzwMinCodeSize) {

      var clearCode = 1 << lzwMinCodeSize;
      var endCode = (1 << lzwMinCodeSize) + 1;
      var bitLength = lzwMinCodeSize + 1;

      // Setup LZWTable
      var table = lzwTable();

      for (var i = 0; i < clearCode; i += 1) {
        table.add(String.fromCharCode(i) );
      }
      table.add(String.fromCharCode(clearCode) );
      table.add(String.fromCharCode(endCode) );

      var byteOut = byteArrayOutputStream();
      var bitOut = bitOutputStream(byteOut);

      // clear code
      bitOut.write(clearCode, bitLength);

      var dataIndex = 0;

      var s = String.fromCharCode(_data[dataIndex]);
      dataIndex += 1;

      while (dataIndex < _data.length) {

        var c = String.fromCharCode(_data[dataIndex]);
        dataIndex += 1;

        if (table.contains(s + c) ) {

          s = s + c;

        } else {

          bitOut.write(table.indexOf(s), bitLength);

          if (table.size() < 0xfff) {

            if (table.size() == (1 << bitLength) ) {
              bitLength += 1;
            }

            table.add(s + c);
          }

          s = c;
        }
      }

      bitOut.write(table.indexOf(s), bitLength);

      // end code
      bitOut.write(endCode, bitLength);

      bitOut.flush();

      return byteOut.toByteArray();
    };

    var lzwTable = function() {

      var _map = {};
      var _size = 0;

      var _this = {};

      _this.add = function(key) {
        if (_this.contains(key) ) {
          throw 'dup key:' + key;
        }
        _map[key] = _size;
        _size += 1;
      };

      _this.size = function() {
        return _size;
      };

      _this.indexOf = function(key) {
        return _map[key];
      };

      _this.contains = function(key) {
        return typeof _map[key] != 'undefined';
      };

      return _this;
    };

    return _this;
  };

  var createDataURL = function(width, height, getPixel) {
    var gif = gifImage(width, height);
    for (var y = 0; y < height; y += 1) {
      for (var x = 0; x < width; x += 1) {
        gif.setPixel(x, y, getPixel(x, y) );
      }
    }

    var b = byteArrayOutputStream();
    gif.write(b);

    var base64 = base64EncodeOutputStream();
    var bytes = b.toByteArray();
    for (var i = 0; i < bytes.length; i += 1) {
      base64.writeByte(bytes[i]);
    }
    base64.flush();

    return 'data:image/gif;base64,' + base64;
  };

  //---------------------------------------------------------------------
  // returns qrcode function.

  return qrcode;
}();

// multibyte support
!function() {

  qrcode.stringToBytesFuncs['UTF-8'] = function(s) {
    // http://stackoverflow.com/questions/18729405/how-to-convert-utf8-string-to-byte-array
    function toUTF8Array(str) {
      var utf8 = [];
      for (var i=0; i < str.length; i++) {
        var charcode = str.charCodeAt(i);
        if (charcode < 0x80) utf8.push(charcode);
        else if (charcode < 0x800) {
          utf8.push(0xc0 | (charcode >> 6),
              0x80 | (charcode & 0x3f));
        }
        else if (charcode < 0xd800 || charcode >= 0xe000) {
          utf8.push(0xe0 | (charcode >> 12),
              0x80 | ((charcode>>6) & 0x3f),
              0x80 | (charcode & 0x3f));
        }
        // surrogate pair
        else {
          i++;
          // UTF-16 encodes 0x10000-0x10FFFF by
          // subtracting 0x10000 and splitting the
          // 20 bits of 0x0-0xFFFFF into two halves
          charcode = 0x10000 + (((charcode & 0x3ff)<<10)
            | (str.charCodeAt(i) & 0x3ff));
          utf8.push(0xf0 | (charcode >>18),
              0x80 | ((charcode>>12) & 0x3f),
              0x80 | ((charcode>>6) & 0x3f),
              0x80 | (charcode & 0x3f));
        }
      }
      return utf8;
    }
    return toUTF8Array(s);
  };

}();

(function (factory) {
  if (typeof define === 'function' && define.amd) {
      define([], factory);
  } else if (typeof exports === 'object') {
      module.exports = factory();
  }
}(function () {
    return qrcode;
}));

</script>
<script>
/* Spelreglerna. Ren logik utan skärm eller nätverk. L = liberal, F = fascistisk, H = Hitler. */
const FASCISTS = {5: 1, 6: 1, 7: 2, 8: 2, 9: 3, 10: 3};
const POWERS = n => n < 7 ? ['', '', 'peek', 'kill', 'kill', ''] : n < 9 ? ['', 'inv', 'special', 'kill', 'kill', ''] : ['inv', 'inv', 'special', 'kill', 'kill', ''];
const rnd = n => { const lim = Math.floor(2 ** 32 / n) * n; let x; do x = crypto.getRandomValues(new Uint32Array(1))[0]; while (x >= lim); return x % n; };
const shuffle = a => { a = [...a]; for (let i = a.length - 1; i > 0; i--) { const j = rnd(i + 1); [a[i], a[j]] = [a[j], a[i]]; } return a; };
const range = n => Array.from({length: n}, (_, i) => i);

function newGame(names) {
  const n = names.length, f = FASCISTS[n];
  const roles = shuffle(['H', ...Array(f).fill('F'), ...Array(n - 1 - f).fill('L')]);
  return {names: [...names], roles, alive: names.map(() => true), phase: 'roles', step: 1, seen: names.map(() => false),
    pres: rnd(n), chan: null, lastP: null, lastC: null, resume: null, deck: shuffle([...Array(6).fill('L'), ...Array(11).fill('F')]), disc: [],
    lib: 0, fas: 0, tracker: 0, votes: names.map(() => null), hand: [], vetoRefused: false, investigated: [], notHitler: [], result: null,
    lastVote: null, log: [], winner: null, why: ''};
}
const living = S => range(S.names.length).filter(i => S.alive[i]);
function eligible(S) {
  const few = living(S).length <= 5;
  return living(S).filter(i => i !== S.pres && i !== S.lastC && (few || i !== S.lastP));
}
function targets(S) {
  return living(S).filter(i => i !== S.pres && !(S.phase === 'inv' && S.investigated.includes(i)));
}
const say = (S, t) => { S.log.push(t); };
const go = (S, phase) => { S.phase = phase; S.step++; };
const win = (S, side, why) => { S.winner = side; S.why = why; go(S, 'over'); };
function nextPresident(S) {
  let i = S.resume ?? S.pres; S.resume = null;
  do i = (i + 1) % S.names.length; while (!S.alive[i]);
  startRound(S, i);
}
function startRound(S, i) {
  S.pres = i; S.chan = null; S.hand = []; S.vetoRefused = false; S.result = null; go(S, 'nominate');
}
function reshuffle(S) {
  if (S.deck.length < 3) { S.deck = shuffle([...S.deck, ...S.disc]); S.disc = []; say(S, 'Lagkorten blandades om.'); }
}
/* Lägger en lag på spelplanen. Ger true om partiet tog slut. */
function enact(S, card) {
  S.tracker = 0;
  if (card === 'L') S.lib++; else S.fas++;
  if (S.lib === 5) { win(S, 'L', 'Fem liberala lagar har antagits.'); return true; }
  if (S.fas === 6) { win(S, 'F', 'Sex fascistiska lagar har antagits.'); return true; }
  return false;
}
function failRound(S) {
  S.tracker++;
  if (S.tracker === 3) {
    const card = S.deck.shift();
    say(S, `Tre regeringar föll i rad. Folket antog en ${card === 'L' ? 'liberal' : 'fascistisk'} lag från högen.`);
    S.lastP = S.lastC = null;
    if (enact(S, card)) return;
    reshuffle(S);
  }
  nextPresident(S);
}
/* Spelare i gör handlingen a. Ger true om den var tillåten. */
function act(S, i, a) {
  const N = S.names, x = a.x;
  if (a.s !== S.step || !S.alive[i]) return false;
  switch (S.phase) {
    case 'roles':
      if (a.k !== 'seen' || S.seen[i]) return false;
      S.seen[i] = true;
      if (S.seen.every(Boolean)) { say(S, `${N[S.pres]} lottades till första president.`); go(S, 'nominate'); }
      return true;
    case 'nominate':
      if (a.k !== 'pick' || i !== S.pres || !eligible(S).includes(x)) return false;
      S.chan = x; S.votes = N.map(() => null); go(S, 'vote');
      return true;
    case 'vote': {
      if (a.k !== 'vote' || S.votes[i] !== null || typeof x !== 'boolean') return false;
      S.votes[i] = x;
      const v = living(S);
      if (v.some(j => S.votes[j] === null)) return true;
      const yes = v.filter(j => S.votes[j]).length, passed = yes * 2 > v.length;
      S.lastVote = {p: S.pres, c: S.chan, votes: [...S.votes], yes, no: v.length - yes, passed};
      say(S, `${N[S.pres]} och ${N[S.chan]}: ${yes} ja, ${v.length - yes} nej. ${passed ? 'Regeringen valdes.' : 'Regeringen föll.'}`);
      if (!passed) { failRound(S); return true; }
      S.lastP = S.pres; S.lastC = S.chan;
      if (S.fas >= 3) {
        if (S.roles[S.chan] === 'H') { win(S, 'F', `${N[S.chan]} är Hitler och valdes till kansler.`); return true; }
        if (!S.notHitler.includes(S.chan)) { S.notHitler.push(S.chan); say(S, `${N[S.chan]} är inte Hitler.`); }
      }
      S.hand = S.deck.splice(0, 3); go(S, 'pcards');
      return true;
    }
    case 'pcards':
      if (a.k !== 'card' || i !== S.pres || ![0, 1, 2].includes(x)) return false;
      S.disc.push(...S.hand.splice(x, 1)); go(S, 'ccards');
      return true;
    case 'ccards': {
      if (i !== S.chan) return false;
      if (a.k === 'veto' && S.fas === 5 && !S.vetoRefused) { go(S, 'veto'); return true; }
      if (a.k !== 'card' || ![0, 1].includes(x)) return false;
      const card = S.hand[x];
      S.disc.push(S.hand[1 - x]); S.hand = [];
      say(S, `${N[S.pres]} och ${N[S.chan]} antog en ${card === 'L' ? 'liberal' : 'fascistisk'} lag.`);
      if (enact(S, card)) return true;
      reshuffle(S);
      const power = card === 'F' ? POWERS(N.length)[S.fas - 1] : '';
      if (!power) nextPresident(S);
      else { if (power === 'peek') S.result = {cards: S.deck.slice(0, 3)}; go(S, power); }
      return true;
    }
    case 'veto':
      if (a.k !== 'answer' || i !== S.pres || typeof x !== 'boolean') return false;
      if (x) {
        S.disc.push(...S.hand); S.hand = []; say(S, `${N[S.pres]} och ${N[S.chan]} lade in veto. Ingen lag antogs.`);
        reshuffle(S); failRound(S);
      } else { S.vetoRefused = true; say(S, `${N[S.pres]} sa nej till kanslerns veto.`); go(S, 'ccards'); }
      return true;
    case 'peek':
      if (a.k !== 'done' || i !== S.pres) return false;
      say(S, `${N[S.pres]} tittade på de tre översta lagkorten.`); nextPresident(S);
      return true;
    case 'inv':
      if (i !== S.pres) return false;
      if (a.k !== 'pick' || !targets(S).includes(x)) return false;
      S.investigated.push(x); S.result = {who: x, party: S.roles[x] === 'L' ? 'L' : 'F'};
      say(S, `${N[S.pres]} granskade ${N[x]}.`); go(S, 'invview');
      return true;
    case 'invview':
      if (a.k !== 'done' || i !== S.pres) return false;
      nextPresident(S);
      return true;
    case 'special':
      if (a.k !== 'pick' || i !== S.pres || !targets(S).includes(x)) return false;
      say(S, `${N[S.pres]} utlyste extraval med ${N[x]} som president.`);
      S.resume = S.pres; startRound(S, x);
      return true;
    case 'kill':
      if (a.k !== 'pick' || i !== S.pres || !targets(S).includes(x)) return false;
      S.alive[x] = false; say(S, `${N[S.pres]} avrättade ${N[x]}.`);
      if (S.roles[x] === 'H') win(S, 'L', `${N[x]} var Hitler och har avrättats.`);
      else nextPresident(S);
      return true;
  }
  return false;
}
/* Det alla vid bordet får se. */
function publicView(S) {
  const {names, alive, phase, step, seen, pres, chan, lastP, lastC, lib, fas, tracker, lastVote, notHitler, investigated, vetoRefused, winner, why} = S;
  return {names, alive, phase, step, seen, pres, chan, lastP, lastC, lib, fas, tracker, lastVote, notHitler, investigated, vetoRefused, winner, why,
    voted: S.votes.map(v => v !== null), deck: S.deck.length, disc: S.disc.length, log: S.log.slice(-60),
    can: phase === 'nominate' ? eligible(S) : ['inv', 'special', 'kill'].includes(phase) ? targets(S) : [],
    roles: phase === 'over' ? S.roles : null};
}
/* Det bara spelare i får se. */
function privateView(S, i) {
  const role = S.roles[i], knows = role === 'F' || (role === 'H' && S.names.length < 7);
  const v = {role, mates: knows ? range(S.names.length).filter(j => j !== i && S.roles[j] !== 'L').map(j => [j, S.roles[j]]) : []};
  if ((S.phase === 'pcards' && i === S.pres) || (S.phase === 'ccards' && i === S.chan)) v.hand = S.hand;
  if (['peek', 'invview'].includes(S.phase) && i === S.pres) v.result = S.result;
  return v;
}

/* Kopplar ihop mobilerna via öppna MQTT-servrar. Allt krypteras med en nyckel ur spelkoden,
   och varje spelares hemligheter dessutom med en nyckel som bara den mobilen och värden har. */
const BROKERS = self.SH_BROKERS || ['wss://broker.emqx.io:8084/mqtt', 'wss://broker.hivemq.com:8884/mqtt', 'wss://test.mosquitto.org:8081/mqtt'];
/* LOCAL: sidan kommer från startfilen på en dator hemma. Då går allt genom den datorn, över http.
   Webbläsarens kryptering finns inte där, så varje mobil hämtar i stället sina kort ur en egen hemlig låda. */
const LOCAL = !!self.SH_LOCAL;
const hex = n => [...crypto.getRandomValues(new Uint8Array(n))].map(x => x.toString(16).padStart(2, '0')).join('');
const enc = new TextEncoder(), dec = new TextDecoder();
const b64 = u => { let s = ''; for (const c of u) s += String.fromCharCode(c); return btoa(s); };
const unb64 = s => Uint8Array.from(atob(s), c => c.charCodeAt(0));
async function seal(key, obj) {
  if (LOCAL) return obj;
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = new Uint8Array(await crypto.subtle.encrypt({name: 'AES-GCM', iv}, key, enc.encode(JSON.stringify(obj))));
  const out = new Uint8Array(12 + ct.length); out.set(iv); out.set(ct, 12);
  return b64(out);
}
async function unseal(key, text) {
  if (LOCAL) return text;
  const u = unb64(text);
  return JSON.parse(dec.decode(await crypto.subtle.decrypt({name: 'AES-GCM', iv: u.slice(0, 12)}, key, u.slice(12))));
}
async function roomKeys(code) {
  const base = await crypto.subtle.importKey('raw', enc.encode(code), 'PBKDF2', false, ['deriveBits']);
  const bits = new Uint8Array(await crypto.subtle.deriveBits({name: 'PBKDF2', hash: 'SHA-256', salt: enc.encode('hemliga-rummet-1'), iterations: 150000}, base, 384));
  return {key: await crypto.subtle.importKey('raw', bits.slice(0, 32), 'AES-GCM', false, ['encrypt', 'decrypt']),
    topic: 'shbord/' + [...bits.slice(32)].map(x => x.toString(16).padStart(2, '0')).join('')};
}
const EC = {name: 'ECDH', namedCurve: 'P-256'};
async function newIdentity() {
  if (LOCAL) return {id: hex(9), priv: hex(18), pub: hex(18)};
  const p = await crypto.subtle.generateKey(EC, true, ['deriveKey']);
  return {id: b64(crypto.getRandomValues(new Uint8Array(9))), priv: await crypto.subtle.exportKey('jwk', p.privateKey),
    pub: b64(new Uint8Array(await crypto.subtle.exportKey('raw', p.publicKey)))};
}
async function pairKey(me, theirs) {
  if (LOCAL) return true;
  const priv = await crypto.subtle.importKey('jwk', me.priv, EC, false, ['deriveKey']);
  const pub = await crypto.subtle.importKey('raw', unb64(theirs), EC, false, []);
  return crypto.subtle.deriveKey({name: 'ECDH', public: pub}, priv, {name: 'AES-GCM', length: 256}, false, ['encrypt', 'decrypt']);
}
/* Minimal MQTT 3.1.1-klient. */
function mqtt(url, topic, onText, onState) {
  let ws, buf = new Uint8Array(0), ping, retry, wait = 1000, up = false, closed = false;
  const str = s => { const b = enc.encode(s); return [b.length >> 8, b.length & 255, ...b]; };
  const packet = (head, body) => { let n = body.length; const len = []; do { let d = n % 128; n = Math.floor(n / 128); if (n) d |= 128; len.push(d); } while (n); return new Uint8Array([head, ...len, ...body]); };
  const setUp = v => { if (up !== v) { up = v; onState(); } };
  function handle(type, body) {
    if (type === 2 && body[1] === 0) ws.send(packet(0x82, [0, 1, ...str(topic), 0]));
    if (type === 9) { wait = 1000; setUp(true); }
    if (type === 3) { const n = body[0] << 8 | body[1]; onText(dec.decode(body.slice(2 + n))); }
  }
  function open() {
    clearTimeout(retry); clearInterval(ping); buf = new Uint8Array(0);
    try { ws = new WebSocket(url, 'mqtt'); } catch { return; }
    const mine = ws; ws.binaryType = 'arraybuffer';
    ws.onopen = () => {
      ws.send(packet(0x10, [...str('MQTT'), 4, 2, 0, 40, ...str('sh' + Math.random().toString(36).slice(2, 14))]));
      ping = setInterval(() => mine.readyState === 1 && mine.send(new Uint8Array([0xC0, 0])), 20000);
    };
    ws.onmessage = e => {
      const add = new Uint8Array(e.data), all = new Uint8Array(buf.length + add.length); all.set(buf); all.set(add, buf.length); buf = all;
      for (;;) {
        let n = 0, p = 1, m = 1, b;
        do { if (p >= buf.length) return; b = buf[p++]; n += (b & 127) * m; m *= 128; } while (b & 128);
        if (buf.length < p + n) return;
        const type = buf[0] >> 4, body = buf.slice(p, p + n); buf = buf.slice(p + n); handle(type, body);
      }
    };
    ws.onclose = () => { if (mine !== ws) return; setUp(false); clearInterval(ping); if (!closed) { retry = setTimeout(open, wait); wait = Math.min(wait * 1.7, 15000); } };
  }
  open();
  return {get up() { return up; }, send: (t, s) => up && ws.readyState === 1 && ws.send(packet(0x30, [...str(t), ...enc.encode(s)])),
    wake: () => { if (!up || ws.readyState !== 1) { wait = 1000; const old = ws; ws = null; old?.close(); open(); } }, close: () => { closed = true; clearTimeout(retry); clearInterval(ping); ws?.close(); }};
}
function openLocalRoom(code, isHost, onMsg, onState) {
  let up = false, closed = false, after = 0, ctl;
  const topic = isHost ? `in-${code}&k=${me.priv}` : `m-${code}-${me.pub}`;
  const setUp = v => { if (up !== v) { up = v; onState(); } };
  (async () => {
    while (!closed) {
      ctl = new AbortController(); const stop = setTimeout(() => ctl.abort(), 22000);
      try {
        const lines = (await (await fetch(`/p?t=${topic}&a=${after}`, {signal: ctl.signal, cache: 'no-store'})).text()).split('\n');
        if (closed) return;
        after = +lines[0] || after; setUp(true);
        for (const l of lines.slice(1)) { let m; try { m = JSON.parse(l); } catch { continue; } await onMsg(m); }
      } catch { if (!closed) { setUp(false); await new Promise(r => setTimeout(r, 700)); } }
      clearTimeout(stop);
    }
  })();
  const post = async t => { try { await fetch('/s', {method: 'POST', body: t}); setUp(true); } catch { setUp(false); } };
  return {get up() { return up; }, wake: () => ctl?.abort(), close: () => { closed = true; ctl?.abort(); },
    send: m => post(isHost ? Object.entries(H.pk).map(([d, box]) => `m-${code}-${box}\t${JSON.stringify({...m, priv: {[d]: m.priv[d]}})}`).join('\n') : `in-${code}\t${JSON.stringify(m)}`)};
}
/* Ett rum: värden lyssnar på /in och sänder på /ut, övriga tvärtom. */
async function openRoom(code, isHost, onMsg, onState) {
  if (LOCAL) return openLocalRoom(code, isHost, onMsg, onState);
  const {key, topic} = await roomKeys(code), hear = topic + (isHost ? '/in' : '/ut'), tell = topic + (isHost ? '/ut' : '/in');
  const seen = new Set();
  const lines = BROKERS.map(u => mqtt(u, hear, async t => {
    const tag = t.slice(0, 24); if (seen.has(tag)) return; seen.add(tag); if (seen.size > 400) seen.delete(seen.values().next().value);
    let m; try { m = await unseal(key, t); } catch { return; } onMsg(m);
  }, () => onState()));
  return {get up() { return lines.some(l => l.up); }, send: async m => { const t = await seal(key, m); lines.forEach(l => l.send(tell, t)); },
    wake: () => lines.forEach(l => l.wake()), close: () => lines.forEach(l => l.close())};
}

const $app = document.getElementById('app'), $dlg = document.getElementById('dlg');
const esc = s => String(s).replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c]));
const store = {get(k) { try { return JSON.parse(localStorage.getItem('sh-' + k)); } catch { return null; } }, set(k, v) { try { v === null ? localStorage.removeItem('sh-' + k) : localStorage.setItem('sh-' + k, JSON.stringify(v)); } catch {} }};
const framed = (() => { try { return self !== top; } catch { return true; } })();
const ABC = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const cleanCode = s => s.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 6);

const ART = {
  L: '<svg viewBox="0 0 64 64" aria-hidden="true"><path d="M4 30c10 1 15-2 19-9C26 12 34 6 46 4c-4 5-5 9-4 14 2-5 8-8 13-6l6 5-7 2c0 14-9 24-22 25l-9 12-4-11C11 43 6 38 4 30z"/></svg>',
  F: '<svg viewBox="0 0 64 64" aria-hidden="true"><path d="M32 4C17 4 8 14 8 27c0 8 4 14 10 17v10h7v-6h4v6h6v-6h4v6h7V44c6-3 10-9 10-17C56 14 47 4 32 4zM22 35a7 7 0 1 1 0-14 7 7 0 0 1 0 14zm20 0a7 7 0 1 1 0-14 7 7 0 0 1 0 14zM32 34l4 8h-8z"/></svg>',
  H: '<svg viewBox="0 0 64 64" aria-hidden="true"><path fill-rule="evenodd" d="M6 10c16 6 36 6 52 0 2 26-8 46-26 50C14 56 4 36 6 10zm9 14c2 6 11 7 14 2-4-3-9-4-14-2zm34 0c-5-2-10-1-14 2 3 5 12 4 14-2zM26 38v7h12v-7zm-3 13c6 3 12 3 18 0-6-1-12-1-18 0z"/></svg>'
};
/* Egna porträtt till rollkorten. Alla är lika stora och ligger i sidan, så att laddningen inte avslöjar något. */
const FACE = {
  L: `<svg viewBox="0 0 240 200" aria-hidden="true"><rect width="240" height="200" fill="#8fc3d3"/><circle cx="176" cy="112" r="62" fill="#f6ead2" opacity=".55"/><path fill="#173f50" d="M28 200c2-46 26-62 58-66h24c32 4 56 20 58 66z"/><path fill="#e9bf94" d="M84 112h28v28l-14 14-14-14z"/><path fill="#f3d0a8" d="M66 74c0-40 64-40 64 0 0 32-14 50-32 50s-32-18-32-50z"/><path fill="#7a3b22" d="M54 68c-2-40 86-48 92-6l12 8c-32 4-70 2-104-2z"/><path fill="#231b1d" d="M80 84h10v5H80zm26 0h10v5h-10zM86 106q12 8 24 0v4q-12 7-24 0z"/><path fill="#c43f2c" d="M84 136l14 16 14-16 6 10-20 16-20-16z"/><path fill="#173f50" d="M140 176l30-30 12 10-26 40z"/><g stroke="#231b1d" stroke-width="5" fill="none"><path d="M162 84q14-26 28 0"/></g><path fill="#231b1d" d="M156 84h40v8h-40zm0 56h40v10h-40z"/><path fill="#f0b93a" d="M160 92h32v48h-32z"/><path fill="#fff4d0" d="M176 100q14 20 0 34-14-14 0-34z"/></svg>`,
  F: `<svg viewBox="0 0 240 200" aria-hidden="true"><rect width="240" height="200" fill="#e0664f"/><path fill="#7d1f16" d="M0 200V60l34-22 30 22v140zm176 0V48l34-26 30 26v152z"/><path fill="#f0b93a" d="M14 84h12v18H14zm22 0h12v18H36zm162-8h12v18h-12z"/><path fill="#171214" d="M40 200c4-54 32-70 62-74h36c30 4 58 20 62 74z"/><path fill="#171214" d="M96 76h48v66H96z"/><path fill="#e9bf94" d="M88 74h64c0 38-12 58-32 58s-32-20-32-58z"/><path fill="#171214" d="M50 70q70-20 140 0v10q-70-14-140 0zM80 66l8-46q32-12 64 0l8 46q-40-10-80 0z"/><path fill="#f6ead2" d="M84 82q36-10 72 0l-6 22q-14 6-24-6h-12q-10 12-24 6z"/><path fill="#171214" d="M94 90q10-4 16 4-10 4-16-4zm52 0q-10-4-16 4 10 4 16-4zM108 116q14 4 26-4-8 12-26 4z"/><path fill="#33191b" d="M70 200l26-62 24 30 24-30 26 62z"/></svg>`,
  H: `<svg viewBox="0 0 240 200" aria-hidden="true"><rect width="240" height="200" fill="#5b1d1a"/><circle cx="120" cy="104" r="84" fill="#f0b93a"/><path fill="#171214" d="M20 200c6-40 40-54 74-58h52c34 4 68 18 74 58z"/><path fill="#171214" d="M80 62l6-50q34-10 68 0l6 50z"/><path fill="#171214" d="M48 62q72-12 144 0v12q-72-10-144 0z"/><path fill="#d23f2c" d="M81 50q39-7 78 0l2 12q-41-6-82 0z"/><path fill="#f6ead2" d="M74 78q46-8 92 0c4 46-12 84-46 94-34-10-50-48-46-94z"/><path fill="#171214" d="M85 100c5 15 24 17 30 5-9-7-20-9-30-5zm70 0c-10-4-21-2-30 5 6 12 25 10 30-5zM98 140q22 16 44 0-22 8-44 0z"/></svg>`
};
const PW = {
  peek: '<path d="M4 20s10-13 20-13 20 13 20 13-10 13-20 13S4 20 4 20z"/><circle cx="24" cy="20" r="5"/>',
  inv: '<circle cx="20" cy="18" r="12"/><path d="M29 27l13 13"/>',
  special: '<path d="M8 22h32v18H8zM18 22V6h12v16M16 28h16"/>',
  kill: '<circle cx="24" cy="24" r="14"/><path d="M24 4v12M24 32v12M4 24h12M32 24h12"/>', '': ''
};
const PWNAME = {peek: 'Titta på korten', inv: 'Granska spelare', special: 'Extraval', kill: 'Avrättning'};
const PWSHORT = {peek: 'Titta', inv: 'Granska', special: 'Extraval', kill: 'Avrätta'};
const law = c => c === 'L' ? 'Liberal lag' : 'Fascistisk lag';
const HERO = `<svg viewBox="0 0 400 300" preserveAspectRatio="xMidYMax slice" role="img" aria-label="Fem skuggfigurer runt ett bord, en av dem håller en mask"><rect width="400" height="300" fill="#d23f2c"/><circle cx="200" cy="150" r="118" fill="#f0b93a"/>
<g fill="#5b1d1a"><path d="M20 300c0-62 18-84 50-88-14-8-18-36-12-52h-14v-8h12v-26h40v26h12v8H94c6 18 2 44-12 52 32 4 50 26 50 88z"/><path d="M268 300c0-62 18-84 50-88-14-8-20-26-18-48-4-34 44-34 40 0 2 22-4 40-18 48 32 4 50 26 50 88z"/></g>
<g fill="#33191b"><path d="M82 300c0-58 16-80 48-86-14-8-20-28-14-46h-16c4-8 8-10 14-10 0-24 36-24 36 0 6 0 10 2 14 10h-16c6 18 0 38-14 46 32 6 48 28 48 86z"/><path d="M222 300c0-58 16-80 48-86-12-8-18-22-16-40-12-34 52-38 46-4 4 20-2 36-14 44 32 6 48 28 48 86z"/></g>
<path fill="#171214" d="M132 300c0-70 20-92 54-98-16-10-22-32-18-54h-22v-9h20l4-40h60l4 40h20v9h-22c4 22-2 44-18 54 34 6 54 28 54 98z"/>
<path fill="#d23f2c" d="M167 134h66v7h-66z"/><g transform="translate(236 176) rotate(14)"><path fill="#f6ead2" d="M0 0c16 6 34 6 50 0 2 26-8 46-25 50C8 46-2 26 0 0z"/><path fill="#171214" d="M9 15c3 6 11 7 14 2-4-3-9-4-14-2zm32 0c-5-2-10-1-14 2 3 5 11 4 14-2zM16 36c6 4 12 4 18 0-6-1-12-1-18 0z"/></g>
<path fill="#171214" d="M218 262c10-30 24-34 44-40l8 12c-10 6-16 16-20 34z"/><path fill="#211a1c" d="M0 300v-22c120-22 280-22 400 0v22z"/></svg>`;

/* ---------- Tillstånd ---------- */
let screen = 'home', H = null, C = null, room = null, view = null, lastHeard = 0, me = null, notice = '';
let setup = store.get('setup') || {names: ['', '', '', '', '']};
let sel = null, open = '', drawn = '', peerKeys = {}, seenAt = {}, lastQ = 0, acts = 0, lockScreen = null;

const localSeats = () => !view ? [] : view.seats.map((d, i) => d === me.id ? i : -1).filter(i => i >= 0);

/* ---------- Värden ---------- */
const saveHost = () => store.set('host', H);
const online = d => d === me.id || (seenAt[d] && Date.now() - seenAt[d] < 16000);
function hostPublic() {
  return {names: H.names, seats: H.seats, on: H.seats.map(d => !!d && online(d)), game: H.S ? publicView(H.S) : null, solo: H.solo};
}
function hostPrivate(d) {
  const p = {}; if (H.S) H.seats.forEach((s, i) => { if (s === d) p[i] = privateView(H.S, i); });
  return p;
}
function applyMsg(d, m) {
  if (m.t === 'claim' && !H.seats[m.i] && H.names[m.i] !== undefined) H.seats[m.i] = d;
  else if (m.t === 'free' && H.seats[m.i] === d && !H.S) H.seats[m.i] = null;
  else if (m.t === 'act' && H.S && H.seats[m.i] === d) act(H.S, m.i, m.a);
}
let sending = false, again = false;
async function broadcast() {
  if (!H || H.solo || !room) return;
  if (sending) { again = true; return; }
  sending = true;
  try {
    const h = H, priv = {};
    for (const d of Object.keys(h.pk)) { if (h.S && h.seats.includes(d)) priv[d] = await seal(await keyFor(d), hostPrivate(d)); }
    if (h === H) { h.q = Math.max(h.q + 1, Date.now()); await room.send({q: h.q, hostPub: me.pub, pub: hostPublic(), acks: h.acks, priv}); }
  } catch (e) { console.warn(e); }
  sending = false; if (again) { again = false; broadcast(); }
}
async function keyFor(d) { return peerKeys[d] ||= await pairKey(me, H.pk[d]); }
function hostChanged() { saveHost(); view = {...hostPublic(), priv: hostPrivate(me.id)}; draw(); broadcast(); }
async function hostHears(m) {
  if (!H || typeof m.d !== 'string' || m.d === me.id) return;
  let fresh = !online(m.d); seenAt[m.d] = Date.now();
  if (!H.pk[m.d]) { if (typeof m.pk !== 'string' || Object.keys(H.pk).length > 40) return; H.pk[m.d] = m.pk; fresh = true; saveHost(); }
  if (m.box) {
    let x; try { x = await unseal(await keyFor(m.d), m.box); } catch { return; }
    if (x.n > (H.acks[m.d] || 0)) { H.acks[m.d] = x.n; applyMsg(m.d, x.m); hostChanged(); } else broadcast();
  } else if (fresh) hostChanged(); else if ((m.q || 0) < H.q) broadcast();
}

/* ---------- Övriga mobiler ---------- */
async function clientHears(m) {
  if (!C || !m.pub || !(m.q > lastQ)) return;
  lastQ = m.q; lastHeard = Date.now();
  if (C.hostPub !== m.hostPub) { C.hostPub = m.hostPub; C.key = null; }
  C.key ||= await pairKey(me, m.hostPub);
  let priv = {}; if (m.priv[me.id]) try { priv = await unseal(C.key, m.priv[me.id]); } catch {}
  if (!C || m.q < lastQ) return;
  if (C.out && (m.acks[me.id] || 0) >= C.out.n) C.out = null;
  view = {...m.pub, priv}; draw();
}
async function clientTell() {
  if (!C || !room) return;
  const m = {d: me.id, pk: me.pub, q: lastQ}, out = C.out;
  if (out && C.key) m.box = await seal(C.key, out);
  room?.send(m);
}
function send(m) {
  if (H) { applyMsg(me.id, m); hostChanged(); return; }
  if (C.out) return;
  C.out = {n: Date.now(), m}; clientTell(); draw();
}
let beat = 0;
setInterval(() => {
  beat++;
  if (H && !H.solo && beat % 4 === 0) { view = {...hostPublic(), priv: hostPrivate(me.id)}; draw(); broadcast(); }
  if (C && (C.out || !view || beat % 5 === 0)) clientTell();
  if (C) draw();
}, 1100);

/* ---------- Starta, gå med, lämna ---------- */
async function connect(code, isHost) {
  room?.close(); room = null;
  const r = await openRoom(code, isHost, isHost ? hostHears : clientHears, () => { if (room === r) { isHost ? broadcast() : clientTell(); draw(); } });
  if ((isHost ? H?.code : C?.code) !== code) { r.close(); return; }
  room = r; draw();
}
function host(names, solo) {
  const code = Array.from({length: 6}, () => ABC[rnd(ABC.length)]).join('');
  H = {code, solo, names, seats: names.map(() => solo ? me.id : null), S: solo ? newGame(names) : null, acks: {}, pk: {}, q: 0};
  peerKeys = {}; seenAt = {}; screen = 'game'; if (!solo) { setHash(code); connect(code, true); } hostChanged(); scrollTo(0, 0);
}
function resumeHost(h) { H = h; peerKeys = {}; screen = 'game'; view = {...hostPublic(), priv: hostPrivate(me.id)}; if (!H.solo) { setHash(H.code); connect(H.code, true); } draw(); }
function join(code) {
  C = {code, out: null, key: null, hostPub: ''}; H = null; view = null; lastQ = 0; lastHeard = 0; screen = 'game';
  store.set('join', code); setHash(code); connect(code, false); draw();
}
function setHash(c) { if (!framed) try { history.replaceState(null, '', c ? '#' + c : location.pathname + location.search); } catch {} }
function leave() {
  room?.close(); room = null; if (H) store.set('host', null); store.set('join', null);
  H = C = view = null; screen = 'home'; setHash(''); draw();
}
async function stayAwake() { try { if (screen === 'game' && document.visibilityState === 'visible' && (!lockScreen || lockScreen.released)) lockScreen = await navigator.wakeLock?.request('screen'); } catch {} }
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') { room?.wake(); clientTell(); broadcast(); stayAwake(); } else { open = ''; drawn = ''; if ($dlg.open) $dlg.close(); draw(); } });
addEventListener('online', () => room?.wake());

/* ---------- Skärmar ---------- */
const btn = (a, label, cls = '', x = '', dis = false) => `<button type="button" data-a="${a}" data-x="${esc(x)}" class="${cls}" ${dis ? 'disabled' : ''}>${label}</button>`;
const N = i => esc(view.names[i]);

function homeView() {
  return `<div class="hero">${HERO}</div><div class="stack"><h1>Secret Hitler</h1>
  <p>Bluffspelet för 5–10 spelare runt samma bord. Appen delar ut hemliga roller, räknar röster och sköter lagkorten.</p>
  ${btn('setup', 'Skapa ett spel', 'go')}
  ${framed ? '' : `<form id="joinf" class="stack"><label for="code">Har någon redan skapat spelet? Skriv in koden.</label><input id="code" class="codein" maxlength="7" autocomplete="off" autocapitalize="characters" spellcheck="false">${btn('join', 'Gå med', 'wide')}</form>`}
  <p id="note" role="status">${esc(notice)}</p>${rules()}
  <p class="small dim">Inofficiell, ideell version. Secret Hitler är skapat av Max Temkin, Mike Boxleiter och Tommy Maranges, illustrerat av Mackenzie Schubert och licensierat under <a href="https://creativecommons.org/licenses/by-nc-sa/4.0/deed.sv">CC BY-NC-SA 4.0</a>. Den här versionen har samma licens. Text, bild och gränssnitt är omgjorda.</p></div>`;
}
function setupView() {
  const k = setup.names.length;
  return `<div class="top"><b>Vilka är med?</b>${btn('home', 'Tillbaka', 'plain')}</div><div class="stack">
  <p>Skriv namnen i den ordning ni sitter, medurs runt bordet. Presidentposten vandrar i samma ordning.</p>
  <ol class="names">${setup.names.map((n, i) => `<li><span class="num">${i + 1}</span><input id="n${i}" data-n="${i}" aria-label="Spelare ${i + 1}" maxlength="14" autocomplete="off" placeholder="Namn" value="${esc(n)}">
  <button type="button" data-a="up" data-x="${i}" aria-label="Flytta upp" ${i ? '' : 'disabled'}>↑</button><button type="button" data-a="down" data-x="${i}" aria-label="Flytta ner" ${i < k - 1 ? '' : 'disabled'}>↓</button><button type="button" data-a="del" data-x="${i}" aria-label="Ta bort" ${k > 5 ? '' : 'disabled'}>×</button></li>`).join('')}</ol>
  ${btn('add', 'Lägg till spelare', 'wide', '', k >= 10)}
  <p id="note" role="status">${esc(notice)}</p>
  ${framed ? `<p class="small dim">Här kan ni spela med en gemensam mobil. För att spela på var sin mobil behöver sidan ligga på en egen webbadress.</p>` : btn('multi', 'Spela på var sin mobil', 'go')}
  ${btn('solo', 'Skicka runt en mobil', framed ? 'go' : 'wide')}</div>`;
}
function lobbyView() {
  const mine = localSeats(), free = view.seats.filter(d => !d).length, url = location.href.split('#')[0] + '#' + H?.code;
  return `<div class="stack">${H ? `<h2>Bjud in de andra</h2><p>Låt dem skanna rutan med kameran, eller öppna sidan och skriva koden.</p><div class="qr">${qrSvg(url)}</div><p class="code" style="text-align:center">${H.code}</p>${LOCAL ? `<p class="link" style="text-align:center">Adress: <b>${esc(location.host)}</b><br>Mobilerna måste vara på samma wifi som datorn.</p>` : ''}${btn('copy', 'Kopiera länken', 'wide', url)}` : ''}
  <h2>${mine.length ? 'Runt bordet' : 'Vem är du?'}</h2><p class="dim">${mine.length ? 'Delar ni mobil? Tryck även på den andras namn. Tryck på ditt eget namn för att ångra.' : 'Tryck på ditt namn.'}</p>
  <div class="free">${view.names.map((n, i) => { const d = view.seats[i], m = mine.includes(i); return btn(m ? 'free' : 'claim', `<span>${i + 1}. ${esc(n)}</span><span>${m ? 'Du' : d ? (view.on[i] ? 'Med' : 'Frånkopplad') : 'Ledig'}</span>`, m ? 'mine' : '', i, !!d && !m || !!C?.out); }).join('')}</div>
  ${H ? btn('start', free ? `Väntar på ${free} till` : 'Dela ut rollerna', 'go', '', free > 0) + lossa() : `<p>${free ? `${free} ${free === 1 ? 'plats' : 'platser'} kvar.` : 'Alla är med. Den som skapade spelet startar.'}</p>`}</div>`;
}
const lossa = () => { const o = H.seats.map((d, i) => d && d !== me.id ? i : -1).filter(i => i >= 0); return o.length ? `<details><summary>Byta mobil för någon</summary><p class="small dim">Lossa platsen, så kan spelaren gå med igen från en annan mobil.</p><div class="pick">${o.map(i => btn('kick', 'Lossa ' + N(i), '', i)).join('')}</div></details>` : ''; };

/* Vad behöver spelare i göra just nu? */
function need(g, i) {
  if (!g.alive[i]) return '';
  if (g.phase === 'roles') return g.seen[i] ? '' : 'role';
  if (g.phase === 'vote') return g.voted[i] ? '' : 'vote';
  if (g.phase === 'ccards') return i === g.chan ? 'ccards' : '';
  if (g.phase === 'over') return '';
  return i === g.pres ? g.phase : '';
}
const BACK = `<div class="back" aria-hidden="true"><svg viewBox="0 0 64 64"><path fill-rule="evenodd" d="M6 14c16 6 36 6 52 0 2 24-8 42-26 46C14 56 4 38 6 14zm9 14c2 6 11 7 14 2-4-3-9-4-14-2zm34 0c-5-2-10-1-14 2 3 5 12 4 14-2zM22 46c6 5 14 5 20 0-6 2-14 2-20 0z"/></svg></div>`;
const SECRET = ['role', 'vote', 'pcards', 'ccards', 'peek', 'invview'];
const COVER = {role: ['Din hemliga roll', 'Se till att ingen annan ser skärmen.', 'Visa min roll'], vote: ['Dags att rösta', '', 'Rösta'], pcards: ['Du är president', 'Du får tre lagkort. Kasta ett, så går de andra två till kanslern.', 'Visa korten'],
  ccards: ['Du är kansler', 'Du får två lagkort. Ett av dem blir lag.', 'Visa korten'], peek: ['Titta på korten', 'Du får se de tre översta lagkorten i högen.', 'Visa korten'], invview: ['Granskningen är klar', 'Bara du får se svaret. Berätta sanningen eller ljug.', 'Visa svaret']};
const PICK = {nominate: ['Välj din kansler', 'Prata gärna med bordet först.', 'Föreslå'], inv: ['Granska en spelare', 'Du får se om spelaren är liberal eller fascist.', 'Granska'], special: ['Utlys extraval', 'Välj vem som blir nästa president.', 'Utse'], kill: ['Avrätta en spelare', 'Spelaren åker ut. Var det Hitler vinner liberalerna.', 'Avrätta']};
function roleCard(p) {
  const t = {L: ['Liberal', 'Du vet inte vilka fascisterna är. Hitta dem.'], F: ['Fascist', 'Skydda Hitler och få igenom fascistiska lagar.'], H: ['Hitler', p.mates.length ? 'Verka liberal och bli vald till kansler.' : 'Fascisterna vet vem du är, men du vet inte vilka de är.']}[p.role];
  return `<div class="role ${p.role}">${FACE[p.role]}<h2>${t[0]}</h2><p>${t[1]}</p>${p.mates.map(([j, r]) => `<p><b>${N(j)}</b> är ${r === 'H' ? 'Hitler' : 'fascist'}.</p>`).join('')}</div>`;
}
const lawBtn = (c, i) => `<button type="button" data-a="sel" data-x="${i}" aria-pressed="${sel === i}" class="law ${c} ${sel === i ? 'on' : ''}">${ART[c]}<span>${law(c)}</span></button>`;
const lawCard = c => `<div class="law ${c}">${ART[c]}<span>${law(c)}</span></div>`;
function taskView(g, mine) {
  const i = mine.find(j => need(g, j)), many = mine.length > 1;
  if (C?.out) return `<section class="task wait"><p>Skickar …</p></section>`;
  if (i === undefined) return `<section class="task wait" role="status"><h3>${waiting(g)}</h3></section>`;
  const k = need(g, i), p = view.priv[i], key = g.step + ':' + i, wrap = h => `<section class="task stack">${h}</section>`;
  if (SECRET.includes(k) && open !== key && (many || k !== 'vote')) {
    const c = COVER[k]; return wrap(`${k === 'vote' ? '' : BACK}<h2>${many ? `Ge mobilen till ${N(i)}` : c[0]}</h2><p>${many ? `${c[0]}. ` : ''}${c[1]}</p>${btn('open', many ? `Jag är ${N(i)}` : c[2], 'go', key)}`);
  }
  if (!p) return wrap('<p>Hämtar dina kort …</p>');
  const ok = (label, a) => btn('do', label, 'go', JSON.stringify({i, a}), sel === null);
  if (k === 'role') return wrap(roleCard(p) + btn('do', 'Jag har sett min roll', 'go', JSON.stringify({i, a: {k: 'seen'}})));
  if (PICK[k]) { const c = PICK[k]; return wrap(`<h2>${many ? N(i) + ': ' : ''}${c[0]}</h2><p>${c[1]}</p><div class="pick">${g.can.map(j => `<button type="button" data-a="sel" data-x="${j}" aria-pressed="${sel === j}" class="${sel === j ? 'on' : ''}">${N(j)}</button>`).join('')}</div>${ok(sel === null ? 'Välj ett namn' : `${c[2]} ${N(sel)}`, {k: 'pick', x: sel})}`); }
  if (k === 'vote') return wrap(`<h2>${N(g.pres)} som president och ${N(g.chan)} som kansler?</h2>${g.fas >= 3 ? `<p>Är ${N(g.chan)} Hitler vinner fascisterna direkt.</p>` : ''}<div class="vote">${[['Ja', 1], ['Nej', 0]].map(([t, v]) => `<button type="button" data-a="sel" data-x="${v}" aria-pressed="${sel === v}" class="${sel === v ? 'on' : ''}"><small>Valsedel</small>${t}</button>`).join('')}</div>${ok('Lägg rösten', {k: 'vote', x: sel === 1})}`);
  if (k === 'pcards') return wrap(`<h2>Välj kortet du kastar</h2><p>De andra två går till ${N(g.chan)}.</p><div class="hand">${(p.hand || []).map(lawBtn).join('')}</div>${ok('Kasta kortet', {k: 'card', x: sel})}`);
  if (k === 'ccards') return wrap(`<h2>Välj kortet som blir lag</h2><div class="hand">${(p.hand || []).map(lawBtn).join('')}</div>${ok('Anta lagen', {k: 'card', x: sel})}${g.fas === 5 ? (g.vetoRefused ? `<p>${N(g.pres)} sa nej till veto. Du måste anta en lag.</p>` : btn('do', 'Föreslå veto', 'wide', JSON.stringify({i, a: {k: 'veto'}}))) : ''}`);
  if (k === 'veto') return wrap(`<h2>${N(g.chan)} vill lägga in veto</h2><p>Säger du ja kastas båda korten och räknaren för fallna regeringar går upp ett steg.</p><div class="pick">${btn('do', 'Ja, veto', '', JSON.stringify({i, a: {k: 'answer', x: true}}))}${btn('do', 'Nej, anta en lag', '', JSON.stringify({i, a: {k: 'answer', x: false}}))}</div>`);
  const r = p.result, done = btn('do', 'Klar', 'go', JSON.stringify({i, a: {k: 'done'}}));
  if (!r) return wrap('<p>Hämtar dina kort …</p>');
  if (k === 'peek') return wrap(`<h2>De tre översta korten</h2><p>Kortet till vänster ligger överst.</p><div class="hand">${r.cards.map(lawCard).join('')}</div>${done}`);
  return wrap(`<div class="role ${r.party}">${ART[r.party]}<h2>${N(r.who)} är ${r.party === 'L' ? 'liberal' : 'fascist'}</h2>${r.party === 'F' ? '<p>Det kan också vara Hitler.</p>' : ''}</div>${done}`);
}
function waiting(g) {
  const list = a => { const n = a.map(N); return n.length > 3 ? `${n.length} spelare` : n.length > 1 ? n.slice(0, -1).join(', ') + ' och ' + n.at(-1) : n[0]; };
  const P = N(g.pres), K = g.chan === null ? '' : N(g.chan);
  return {roles: `Väntar på att ${list(range(g.names.length).filter(i => !g.seen[i]))} ska se sin roll`, nominate: `${P} är president och väljer kansler`, vote: `Väntar på röst från ${list(range(g.names.length).filter(i => g.alive[i] && !g.voted[i]))}`,
    pcards: `${P} kastar ett av tre lagkort`, ccards: `${K} väljer vilken lag som antas`, veto: `${K} vill lägga in veto. ${P} bestämmer`, peek: `${P} tittar på de tre översta korten`, inv: `${P} väljer någon att granska`, invview: `${P} läser svaret på granskningen`, special: `${P} utser nästa president`, kill: `${P} väljer någon att avrätta`}[g.phase];
}
function tableView(g, mine) {
  const n = g.names.length;
  return `<div class="table ${n > 8 ? 'many' : ''}"><div class="top-t">${g.phase === 'vote' ? 'Omröstning' : `Lagkort i högen: ${g.deck}<br>Kastade: ${g.disc}`}</div>${g.names.map((x, i) => {
    const a = 2 * Math.PI * i / n - Math.PI / 2, dead = !g.alive[i], lim = !dead && g.phase === 'nominate' && i !== g.pres && !g.can.includes(i);
    const tag = dead ? 'Avrättad' : i === g.pres ? 'President' : i === g.chan ? 'Kansler' : lim ? 'Satt nyss' : !view.on[i] ? 'Frånkopplad' : g.phase === 'vote' && g.voted[i] ? 'Har röstat' : g.notHitler.includes(i) ? 'Ej Hitler' : '';
    return `<div class="seat ${dead ? 'dead' : i === g.pres ? 'pres' : i === g.chan ? 'chan' : ''} ${mine.length === 1 && mine[0] === i ? 'me' : ''}" style="left:${50 + 37 * Math.cos(a)}%;top:${50 + 42 * Math.sin(a)}%"><span class="pill"><b>${esc(x)}</b>${tag ? `<small>${tag}</small>` : ''}</span></div>`; }).join('')}</div>`;
}
function boardView(g) {
  const pw = POWERS(g.names.length);
  const slots = (side, k, n) => range(n).map(i => `<div class="slot ${i < k ? 'full' : ''}">${i < k ? ART[side] : side === 'F' ? (i === 5 ? 'Vinst' : pw[i] ? `<span><svg class="pw" viewBox="0 0 48 48" aria-hidden="true">${PW[pw[i]]}</svg>${PWSHORT[pw[i]]}</span>` : '') : i === 4 ? 'Vinst' : ''}</div>`).join('');
  const next = g.fas < 5 && pw[g.fas];
  return `<div class="board"><div class="track L"><header><h3>Liberala lagar</h3><span>${g.lib} av 5</span></header><div class="slots" style="--n:5">${slots('L', g.lib, 5)}</div></div>
  <div class="track F"><header><h3>Fascistiska lagar</h3><span>${g.fas} av 6</span></header><div class="slots" style="--n:6">${slots('F', g.fas, 6)}</div>${next ? `<p class="small" style="margin-bottom:0">Nästa fascistiska lag ger: ${PWNAME[next].toLowerCase()}</p>` : ''}</div>
  <div class="meta"><span>Fallna regeringar i rad <span class="dots" role="img" aria-label="${g.tracker} av 3">${[1, 2, 3].map(i => `<i class="${i <= g.tracker ? 'on' : ''}"></i>`).join('')}</span></span></div>
  ${g.fas >= 3 && g.phase !== 'over' ? `<div class="meta"><span>Väljs Hitler till kansler nu vinner fascisterna.${g.fas === 5 ? ' Vetorätten gäller.' : ''}</span></div>` : ''}</div>`;
}
function voteView(g) {
  const v = g.lastVote; if (!v) return '';
  return `<div class="dead-n"><h3>${v.passed ? 'Regeringen valdes' : 'Regeringen föll'}: ${v.yes} ja, ${v.no} nej</h3><p class="small dim">${N(v.p)} som president, ${N(v.c)} som kansler</p><div class="who">${v.votes.map((x, i) => x === null ? '' : `<div><span>${N(i)}</span><b class="${x ? 'ja' : 'nej'}">${x ? 'Ja' : 'Nej'}</b></div>`).join('')}</div></div>`;
}
/* Det som hänt sedan den senaste omröstningen. */
function newsView(g) {
  const at = g.log.findLastIndex(t => / ja, \d+ nej\./.test(t)), news = g.log.slice(at + 1);
  return news.length ? `<div class="dead-n" role="status">${news.map(t => `<p>${esc(t)}</p>`).join('')}</div>` : '';
}
function gameView() {
  const g = view.game, mine = localSeats(), stale = C && Date.now() - lastHeard > 14000;
  let h = `<div class="top"><b>Secret Hitler</b><span>${mine.length && g.phase !== 'over' && g.phase !== 'roles' ? btn('role', 'Min roll') : ''} ${btn('menu', 'Meny')}</span></div>`;
  if (room && !room.up) h += `<p class="bad" role="status">Ingen kontakt med nätet. Försöker igen …</p>`;
  else if (stale) h += `<p class="bad" role="status">Får inget svar från den som skapade spelet. Be personen öppna sidan igen.</p>`;
  if (g.phase === 'over') {
    h += `<div class="end ${g.winner}"><h1>${g.winner === 'L' ? 'Liberalerna' : 'Fascisterna'} vann</h1><p>${esc(g.why)}</p></div><div class="who" style="font-size:18px">${g.names.map((n, i) => `<div><span>${esc(n)}</span><b class="${g.roles[i] === 'L' ? 'ja' : 'nej'}">${{L: 'Liberal', F: 'Fascist', H: 'Hitler'}[g.roles[i]]}</b></div>`).join('')}</div>${H ? btn('again', 'Spela igen', 'go') : '<p class="dim">Den som skapade spelet kan starta ett nytt parti.</p>'}<div style="height:18px"></div>`;
  } else {
    if (!mine.length) { const free = view.seats.map((d, i) => d ? -1 : i).filter(i => i >= 0); h += free.length ? `<section class="task stack"><h2>Vem är du?</h2><div class="pick">${free.map(i => btn('claim', N(i), '', i)).join('')}</div></section>` : H ? '' : `<p class="dead-n">Du tittar på. Alla platser är tagna.</p>`; }
    if (mine.length === 1 && !g.alive[mine[0]]) h += `<p class="dead-n">Du är avrättad. Du får titta på, men inte prata om spelet eller avslöja din roll.</p>`;
    h += taskView(g, mine);
  }
  h += newsView(g) + voteView(g) + boardView(g) + tableView(g, mine);
  h += `<details id="d-log"><summary>Vad har hänt?</summary><ol class="small">${g.log.map(t => `<li>${esc(t)}</li>`).join('')}</ol></details>${rules()}`;
  return h;
}
function rules() {
  return `<details id="d-rules"><summary>Så spelar ni</summary><div class="small stack"><p><b>Liberalerna vinner</b> med fem liberala lagar eller om Hitler avrättas. <b>Fascisterna vinner</b> med sex fascistiska lagar, eller om Hitler väljs till kansler när minst tre fascistiska lagar är antagna.</p>
  <p><b>Val.</b> Presidenten föreslår en kansler och alla röstar. Det krävs fler ja än nej. Den senast valda presidenten och kanslern kan inte bli kansler direkt igen. När högst fem spelare lever gäller spärren bara kanslern.</p>
  <p><b>Lagar.</b> Presidenten kastar ett av tre kort och kanslern antar ett av de två andra. Prata inte om korten förrän lagen är antagen. Sedan får båda ljuga om vad de fick.</p>
  <p><b>Fallna regeringar.</b> Efter tre i rad antas det översta kortet i högen, utan specialkraft.</p>
  <p><b>Specialkrafter.</b> Vissa fascistiska lagar ger presidenten en kraft: titta på korten, granska en spelare, utlysa extraval eller avrätta någon.</p>
  <p><b>Veto.</b> Efter fem fascistiska lagar kan kanslern föreslå veto. Går presidenten med på det kastas båda korten.</p>
  <p>Högen har 6 liberala och 11 fascistiska lagar.</p></div></details>`;
}
function qrSvg(t) { const q = qrcode(0, 'M'); q.addData(t); q.make(); return q.createSvgTag({cellSize: 4, margin: 0, scalable: true}); }

function draw() {
  let h;
  if (screen === 'home') h = homeView();
  else if (screen === 'setup') h = setupView();
  else if (!view) h = `<div class="top"><b>${esc(C?.code || '')}</b>${btn('leave', 'Avbryt', 'plain')}</div><section class="task wait"><h2>Letar efter spelet</h2><p>${room?.up ? 'Den som skapade spelet behöver ha sidan öppen. Kontrollera annars koden.' : 'Ansluter till nätet …'}</p></section>`;
  else if (!view.game) h = `<div class="top"><b>Secret Hitler</b>${btn('menu', 'Meny')}</div>${room && !room.up ? '<p class="bad" role="status">Ansluter till nätet …</p>' : C && Date.now() - lastHeard > 14000 ? '<p class="bad" role="status">Får inget svar från den som skapade spelet.</p>' : ''}${lobbyView()}`;
  else {
    const g = view.game, tag = g.step + ':' + localSeats().find(j => need(g, j));
    if (tag !== acts) { acts = tag; sel = null; if ($dlg.open && $dlg.dataset.k === 'role') $dlg.close(); scrollTo(0, 0); }
    h = gameView();
  }
  if (h === drawn) return;
  const openD = [...$app.querySelectorAll('details[open]')].map(d => d.id), f = document.activeElement, fk = f?.dataset?.a && $app.contains(f) ? [f.dataset.a, f.dataset.x] : null;
  drawn = h; $app.innerHTML = h;
  openD.forEach(id => id && document.getElementById(id)?.setAttribute('open', ''));
  if (fk) [...$app.querySelectorAll('button')].find(b => b.dataset.a === fk[0] && b.dataset.x === fk[1])?.focus({preventScroll: true});
}
function dialog(kind, html) { $dlg.dataset.k = kind; $dlg.innerHTML = html; if (!$dlg.open) $dlg.showModal(); }
function readNames() {
  const names = setup.names.map(n => n.trim()).filter(Boolean);
  if (names.length < 5) notice = `Skriv in minst fem namn. Nu är det ${names.length}.`;
  else if (new Set(names.map(n => n.toLowerCase())).size < names.length) notice = 'Två spelare har samma namn. Ändra det ena.';
  else { notice = ''; return names; }
  draw(); document.getElementById('note')?.scrollIntoView({block: 'center'}); return null;
}
const saveSetup = () => { store.set('setup', setup); draw(); };
const DO = {
  setup() { notice = ''; screen = 'setup'; draw(); scrollTo(0, 0); }, home() { notice = ''; screen = 'home'; draw(); },
  join() { const c = cleanCode(document.getElementById('code').value); if (c.length < 6) { document.getElementById('note').textContent = 'Koden har sex tecken.'; return; } notice = ''; join(c); },
  add() { setup.names.push(''); saveSetup(); document.getElementById('n' + (setup.names.length - 1)).focus(); },
  del(x) { setup.names.splice(x, 1); saveSetup(); },
  up(x) { const a = setup.names; [a[x - 1], a[x]] = [a[x], a[x - 1]]; saveSetup(); }, down(x) { DO.up(+x + 1); },
  multi() { const n = readNames(); if (n) host(n, false); }, solo() { const n = readNames(); if (n) host(n, true); },
  claim(x) { send({t: 'claim', i: +x}); }, free(x) { send({t: 'free', i: +x}); },
  start() { if (H && !H.S && H.seats.every(Boolean)) { H.S = newGame(H.names); hostChanged(); scrollTo(0, 0); } },
  again() { if (H?.S?.phase !== 'over') return; const step = H.S.step; H.S = newGame(H.names); H.S.step = step + 1; hostChanged(); scrollTo(0, 0); },
  kick(x) { H.seats[x] = null; if ($dlg.open) $dlg.close(); hostChanged(); },
  copy(x, b) { const show = () => { b.outerHTML = `<p class="link">${esc(x)}</p>`; }; navigator.clipboard ? navigator.clipboard.writeText(x).then(() => { b.textContent = 'Länken är kopierad'; }, show) : show(); },
  open(x) { open = x; draw(); }, sel(x) { sel = +x; draw(); },
  do(x) { const {i, a} = JSON.parse(x), g = view.game; open = ''; sel = null; send({t: 'act', i, a: {...a, s: g.step}}); },
  role() {
    const mine = localSeats();
    if (mine.length === 1) DO.show(mine[0]);
    else dialog('role', `<div class="stack"><h2>Vems roll?</h2><div class="pick">${mine.map(i => btn('show', N(i), '', i)).join('')}</div>${btn('close', 'Stäng', 'wide')}</div>`);
  },
  show(x) { dialog('role', `<div class="stack"><h2>${N(x)}</h2><p>Se till att ingen annan ser skärmen.</p>${btn('reveal', 'Visa min roll', 'go', x)}${btn('close', 'Stäng', 'wide')}</div>`); },
  reveal(x) { const p = view.priv[x]; if (p) dialog('role', `<div class="stack">${roleCard(p)}${btn('close', 'Dölj', 'go')}</div>`); },
  menu() {
    dialog('menu', `<div class="stack"><h2>Meny</h2>${!H?.solo ? `<p>Spelkod: <b>${esc(H?.code || C.code)}</b></p>` : ''}${H && !H.solo && H.S ? lossa() : ''}${H ? '<p class="small dim">Partiet sparas på den här mobilen. Ha sidan öppen så länge ni spelar.</p>' : ''}${btn('ask', H ? 'Avsluta spelet' : 'Lämna spelet', 'wide')}${btn('close', 'Fortsätt spela', 'go')}</div>`);
  },
  ask() { dialog('menu', `<div class="stack"><h2>${H ? 'Avsluta för alla?' : 'Lämna spelet?'}</h2><p>${H ? 'Partiet går inte att få tillbaka.' : 'Du kan gå med igen med samma kod och från samma mobil.'}</p>${btn('leave', H ? 'Avsluta spelet' : 'Lämna spelet', 'wide')}${btn('close', 'Fortsätt spela', 'go')}</div>`); },
  close() { $dlg.close(); $dlg.innerHTML = ''; }, leave() { if ($dlg.open) $dlg.close(); $dlg.innerHTML = ''; leave(); }
};
document.addEventListener('click', e => { const b = e.target.closest('button[data-a]'); if (!b || b.disabled) return; stayAwake(); DO[b.dataset.a]?.(b.dataset.x, b); });
document.addEventListener('input', e => { if (e.target.dataset.n !== undefined) { setup.names[e.target.dataset.n] = e.target.value; store.set('setup', setup); drawn = ''; notice = ''; document.getElementById('note').textContent = ''; } });
document.addEventListener('keydown', e => { if (e.key !== 'Enter' || e.target.dataset?.n === undefined) return; const i = +e.target.dataset.n + 1; if (i < setup.names.length) document.getElementById('n' + i).focus(); else e.target.blur(); });
document.addEventListener('submit', e => { e.preventDefault(); DO.join(); });
addEventListener('hashchange', () => { const c = cleanCode(location.hash); if (!framed && c.length === 6 && c !== (H?.code || C?.code)) { if (H && !H.solo && H.S) setHash(H.code); else join(c); } });

(async () => {
  me = store.get('me'); if (!me) { me = await newIdentity(); store.set('me', me); }
  const c = framed ? '' : cleanCode(location.hash), h = store.get('host');
  if (h && (c.length !== 6 || c === h.code)) resumeHost(h);
  else if (c.length === 6) join(c);
  else if (!framed && store.get('join')) join(store.get('join'));
  else draw();
})();
</script></body></html>
