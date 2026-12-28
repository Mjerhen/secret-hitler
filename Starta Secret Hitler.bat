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

/* Originalets bilder */
img{display:block;max-width:100%}.hid{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%)}
.hero{background:radial-gradient(circle at 50% 46%,#f0b93a 0 min(44vw,210px),#0000 calc(min(44vw,210px) + 1px)),var(--fas);padding:max(34px,env(safe-area-inset-top)) 16px 0;text-align:center}
.hero .i-logo{width:min(78vw,360px);margin:0 auto}.hero div{display:flex;justify-content:center;gap:28px;margin:18px 0 -46px}.hero .i-parti{width:min(34vw,150px)}
.role img{width:100%;height:auto;aspect-ratio:420/440;object-fit:cover;object-position:top;border-bottom:5px solid var(--card);margin-bottom:12px}
.role{min-height:560px}.role.party{min-height:0;padding-top:20px}.role.party img{width:60%;aspect-ratio:1;border:0;margin:0 auto 12px}
.task button.law,.law,.task button.law.on,.task button.law.F.on,.task .law.L,.task .law.F{aspect-ratio:auto;background:none;border:0;outline:0;box-shadow:none;padding:0;color:var(--cardink);justify-content:flex-start;gap:8px}
.law img{width:100%;border-radius:8px;box-shadow:0 3px 0 #0005}.task button.law.on img{outline:5px solid var(--sun);box-shadow:0 0 0 7px var(--cardink)}
.slot,.F .slot{aspect-ratio:220/337;padding:0}.slot span{justify-items:center;gap:4px}.slot .i-kraft{width:25px}.slot .i-parti{width:34px}
.slot.full{border:0;background:none;box-shadow:0 2px 0 #0005;overflow:hidden}.slot.full img{width:100%}
.task .vote button:not(.go),.task .vote button.on:not(.go){background:none;border:0;padding:0;min-height:0;font:600 19px "Jost",sans-serif;box-shadow:none}
.vote img{width:100%;border-radius:6px;box-shadow:0 3px 0 #0004}.task .vote button.on img{outline:5px solid var(--sun);box-shadow:0 0 0 7px var(--cardink)}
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
const IMG = {
 "ja": "data:image/webp;base64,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",
 "kraft-inv": "data:image/webp;base64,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",
 "kraft-kill": "data:image/webp;base64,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",
 "kraft-peek": "data:image/webp;base64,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",
 "kraft-special": "data:image/webp;base64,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",
 "lag-F": "data:image/webp;base64,UklGRl4ZAABXRUJQVlA4IFIZAACwdACdASrcAFEBPmEqkkWkIqIUCmY0QAYEsjd8E7P4jBXAlTfqO3w7b478sPb0tj+Q/G/Mxlr7Xv5frH/yn/B9mH6q/4vuIfp10pvMP/TP8b+zHuvf6j9nPer+z/sAf0X/Vf//10PZD9A/+eee3+8/wvf2j/jfu/7Wv//1kLzL/cfxg8I/7/+S/Zoetfa7QW/kv3C/I/3b9o/7V74d9vyR/yPUI/If57/hv61wKe2+YX7AfSf9X/dfGa/pfQ75pPcB/nv9e/2vHF/g/UE/ov9b9WH+78hP5x/r/YT/nP90A5bnQMWc5FkAzp75llnn4NfLvauSQCJMPjk7mjLVI5OWW83fdSWp3JanaLnqEiPEeoU8/WF3+Ul7xVvKajv7XS+11ROSvh63Vta6Lswmi6gZoT0oQnNsASziJ+RaW72OPgwU8975oswr7aXrjxI8hyaagfvCM9OkFT3pGLtXmhPQME8lEieARj9KOQdgKCXB/PS0xT126sAO9fSWg7S/dC/3UlN2SawfcMFAzA/kqGdLL9ar1JYupQmkWiQEfdZtwP+3dV1xljs/UbwtEVBiL8SmiEbgxRAgA441WPQmCBGHhQh1T+AEnpY5iHdeqRDlDkeE+/FGTIosC8iPk9b3ZFJV4NRvCmh2+Y7EQhtsPvWh0OPMyAQ4xi2PzaDbzi8X4U+itt/hEQ1U7RSwRMZs+KZ6qP1eN37jJkPG+twiIUi6LO4DmhkTayjo1ubKqCzYs7y8L5cVvvhaJNwunp24S/iqf2Q3OIEiFCtPcVgsqRGUabZmPrlWmsbxk+abt0OJHgV95EYmPWIfKtxt1hw51GTmNuXwsor7nEskVnAwtPhgnMjf1uVy0bJXY4Bj4utGVC9t8JyqzFuveRig1Zih5zr2Nsveb4+0hVhULQH94PQRtvWYbw/sZ/fagSlyDrzakOi8weOFAxAgAwT5+LrvzhYcZPIMbWSukKJOBcxImCVcf0L7waMs5p9fVisK+9KmkYJfAsnxOWVTFN2fyNui+o9wYicX0hGa5Y9FSbVju5bFRDgFnyAWZeju0Bk43AvdXqzsXq2nboCHy0eYWf5hZr8VKE9tXmgcjaH+YWf5hZ/YTcY9DIUXYCezUyfoWi7sDhxlC3+gOf/Xn0+gDEeZpWT0/2ntf3Ygr6ozJ2jMnaMeJM0Hsv4OzhwL4YZDSKSdozJ2YcJilNGTF2J2LOJZzr+tl3tXJstUIdgf9YHdHHKaB/9533333PAuPP1z9AAA/p2umVv9LQOUi4PnqTwQtGn46r6pTDDrR/bhQkoPzUFClteazWb6b89+UOXAL0W6zAfmTAt6y184RbXsfwKDcBBT8TjafgdoQ82iwYH63IWoDK9lG4KQexo/Ua8r9gk8OGP3oFS3mykzdvrfzbmDhT/zzHWUYiJVftnHf8krAB6MT+Q6uVMBeYJPx/AdhRsHXTs0CN/5s3+XmL89Pj6yYYQicIZgMhm8VTGIAkRQam9ARHUHQfg2TLsP3/zr9ARwssJhCwYuFt/Jx2Y1ShEPFJZE17AP9f5eHBvK2GY2t27U++aHLo1J8iLfdDdaPNNasLguqQhrJ6QIn6ZcCNgLcKve5BPrC3XsZRqgieiY4M4PnmULNcbGcq7xemTlEQEygYQgSjpuqQXOMbtJxWcbdWP63ejuO5+IAp3AmNBO0Dfn1Jdi+mduxGAEG7XP+1RzmOUe8H0el1qRGVR+ofxMtSEftvyaHcJgpZoyntxAgHB/CAiYDQ8p4DWyQcpckErILOSBYezoWFamlriC/wCyc9CXT3aeD9w/AJ45fi2a1pbwbCDksBlQ8zTqeWeFoQHt9cttmwGlR9bl5oUN5IOm7c/IDUGyxfo4N3RBIjhPGLhwp8DF67u4gGiQTSoU10fLYzthqqfnZmKY/iYXEyuZGUmaAQTvOXKsteBp63oTXXVDyecq9r5JwBTD7J9gUGGGwPGrZ8KtZ0dME4DxphndQSTcEZG52paupod9q1QaDN4bR5E89Wo+YkGZ0HrSrFHoar0aP7g/9IjJPRxgSizCfu+iuruJ4TEsXIPv9deBwsgisIOsbonKfFcxXlqXI3CaATPxPmLFRVYnbHysn4TvBP8wDFOvWLiig/s5FTqZ9MvJs/zLQvgrKkUWBM/dHeX+/c8z8aV6yk8VmbLPNPWc9JziNdpukawiL/pIMbSShTdd64D/RuSOYshiq+bZ/6ml7U48FfL25gnZMWefK/98/qwhSqmBhXLd/p45hlsbwPOpzqRP9q6n+JY4ppu9m6mi9n2lLoHzfmLZG5xPRD2O5VcuXFTLsLjCAQuuH0wiO6OxD+eUbrPw7k38gSZhR8ZJIek/pwBmdzbVKg1/PBLdNRYCeXL/bkQulNPUFjvmI9rPnLj3zI3mo4d6KEjyVsPleEF0mtQpafUgVbwtDNMntOtpAsWGkuOZSBTIAfnbM3/j1IO7b1aTYYX9ItMw6wUiL5B5lNan/HLpIeiOBukB2QET3YSUABofBq07OWR9qQ2rKIrIRXiDRzKd0tDp/ItsCDys5PBw9UUDlc/PbglNoisgq3AoEV3ei4/dEMVSZbUGNJg230QcL3/HjoEYbTwXE28IY7d6wc07Fz4OSCDZ33aUCn5qt7/FKurfvr4XX9I79K66zLtD3tk4uOx2tVaWHXsOyh4PGpYFiJ0bASeXeovRhDZB9T8eyM1pHVdKZjj+59YO0D94yk6LtSkcV5LTRjtDxVk4BXxeTFtobVWv1WIQMzzTQ7gmdBfvjnpd/WqJpGo8Ho8Isp3y4Ge1y9MpUWnD+iqjf1gNP2VtFocRNrQe6hTqHD40Uaoi4/o3/rGGqIWr/65+SbB9yhSFyut8eNvZd9tMkcG9QKtOgii90x0vj0hkSjQ2VfKzjoFLWMXnRJKJvZEML2CUKdOPTgRPGy4jY9X238fnCORVr1EsOJB2alFXOzbO+SgDWBhfXXoiLl4rGgKGB40xyFA4UCFkz4SAwpwEjD+JRbp/wJ77gaddn9k6JZVNLsGyhjEoO9r8MdpWgFh62wZ8AVegwKdbs4FVmEiYnn8K4Pv85jcRkC1BUqUZm/VzfboQKs/Ne84szVaHB5dim9rjEYqEMgbI78AAABUe1CKNpaT/xzokj4I6db2s4Gbf29nS2FowFaOYzAFlSO75Kz4UEPey7cSiZ2mWxFDrhN4ZZwODox6CQ5x7Xz5a0aRiyIJfdTFf8+SHlQxeTq6qGI9KqR/sufci1LCKrakHfLQEfCxcJB5eQJhP3u6cf+OYQjjXROtlc39vb1CRkI+WeXidpeZ5KyPAp7fLRA5uSF1WDjY6GyhZ8tbyRIFh7OBs65hIu7voH8N81sLxprlSfEMB+rp8uf2sizaxC4meEq5UHOen3P9dDj4oaVOGTVa/Z2+7+Ul0Kcybo5xxAo5rQKWG8n1dFxO/oYHZpUdi74SwqKxwR3x28ei8OK2e8jCJ8i0vLddjgngGcfaIc4y2ua5SOtBsiP5KQFPAph3oR1JMd1Y3sff71UcUjIfUj053In4pvJ0w3DIZ8QQWetHY5/t+VQSp0C/GLRMlR9zqlynPSPX7S8KGkyzHc+fgZyyHx+MEvFmZmEQPzV3RXVFO2RQP/HGptC5isxBwveRdi1z4w5YOESND49GY8iAjKMeOs34BQMAzihB/6/ShlOpDDGuefYYkoAVt1W1VMQ7qvaeNd4jnMpUxxfrXhN8krK3+6GFaAet6Eoq/yHiBvqQBISCXVtf+ro/NdIy5YBtk+f7e7JxCPIQ/iKHEY77phEIK41KsUXwnEGa5qg64JkEOgpNOXus5LwEkHkwHrL1MByharH1oN3MEub8Q+wTo7gyOR1jHAtVBDR65/Ggds2B9RlUp9vcz2OqNnhspmWKCQCNuCNy2neW6quwpERFguBtI4Uq0eFI8qK6e9Uvdkdzar15rNCA+2LkEEyvwA4npzSsjGPUWpv/+BB52y5/XScYFSvTa3yH4lqQaD8F181nu+lQwtADe47wsy++QE4WiQ2IaoS+Atm9vzV6NleJ7mJ2DhHybmnsj48mDu2lHHFqm3zU7cG6Et5KwMI/+ENn4rp11/nFiu2zqeqrYmMCTLtcYN+L1lUsnyFz4KLXtXi0St76BvdC4nB50IIvw+K/sQzRk9/2qp2kaycTlPUQ84HeJQ0noZ4GzHH4j7VDx3380eMctYn9hOykAX0cUpM/mY7UrKgPaTTHtNkfj0qk1GD+DgiGM8RYYNYv9seY27c7BIWd9Rf4CLb+TA2bWdF/jz1ODJJXGcjOy04wr2U9RZc+m+uKJkY8GeXphhx2jDl9uCMKBUShIyD4nW/4xpBn9Ce8NZE6vR7YDSXZBUg4Zt/UUNhtKmqTjmmYa85uPuJ+8/5tPZRDfDAma1aB67B2ftugyCBPtBjJB9fAtKpgK07RoIzrC6s+GYP8/v7A3hDyten5nOTfs/A5tJIN6FhFvyDfgPGewfZOA5/LzW4OEHI2rcnjhZhdYVGpP/oGWZHBxMHaDdJ2JIma6ZGa8Pfj4eD6uGoFrZj1fYROQUDJBvQhrpkNntpPxtgJJcpoJirEO3UfbX4tZeKXljBlEaFF9DOKQC07jDmDNEz3j8ct4qC4/7Ez/Y/Kjs5QAE97wmni4jV1a0d7abKZbJCnTBR5E/f2cI86iyPhQgNhciH/kTQFF+gu61XT43TO1rk/JR2Kvc/r9gfLwj71MSOvPTsSPzvmw+Wpq7aYER/jyBt678nEV0G7a2eq6u9TD0k/a7Lu7w8TvVomRvmzLSVsO7dyBe6Zxz/2iOzCRMnusrF35HSy8ACSvhvpQVMLx4aerBuUxP18vHUQHYK1Zocigead0MAXuVCdbfRA0tNqAnfzRdMEHRM39CPT/EgRmDSgA/mb0E0W2OrqjgaTkBcLssV1FtlztyrCOtQolYNoLBx7sj59buGMwUepsySadOxS+TxeuGZZC+c/Hfw8nk8B8YaAPvuHBuEmbIbDHr60Qg/CXZubZS6WZb52ZZu0reZcm12S16p5iXU6vlKnsQRIuEbN6NoL8N3Z8rHD0C95QivFD+50oEPUrKvR96nPOxbXHKJLYxy/cFSi0DY+BJDux4PyWSTC5rCP3rhaSrRm12nPawjYkeIm73yx/hkpWQhq9tQpTPnTfFxYTEmi7cB8/72lf7KyLgrKw8dKUsPy4fV2BgyRhiTTVj/HMEcdjSumAdsUedJw+a3ZPTTlCGk2XBsedlupKGWZiWxRDb+GeOXVK2H2WLGT7TVWqvGq9Y7jiz1OweN5rqXe8SNCsANtw1m22KdCSoAe+7VK3P2YopjTQLkeYSxTvANAChaY3mngHfWgJcXfc5c+tS5exLV+0R45A/UcLKF4W6yvO71ezWjHwuZoNlbsODqmRvtdOTQjlVv2nUCsrrD2q8dAnfYzyGFxlK7ZXnRFonmczMRNHgbZAa0oQvJ/DzTDLzWDL9HIvQiDov7Lbs7HkcInK2Vla+eyqhAboUfFgYy5B2bBfhAkst+TF06u+aVR9ev9s+IwEbitu3Zb7lG+ib7DFHwibLiwFxU3P41N3/FUmrlkKQMm7OJ8SmisrAF/aadYfVafc+cLGGS+HXqjbmb6loHFc6cm3I4y+MX0xtb3cv23PJc8T3umJDL6wsJakYci1JbIPwcKMfRw86vyeJgMy8WiO8+TLQmw53hNJCjjWeEoNc8KickU+R0HkWBr9YJMyFDag4pjwWz/5sBVx7fg9S1B09L2obkFyYlXuBjqnMocMmSyOEEe6gBekW4uSSXXRtWb2Rr6RjBI8zmc8gtGEmxamsJUaJpQ/4Z5/BBh63g5yYHXq5b9WGOEj7/9gSZ+kYITm5ufM1mnmBee++NYTrk7ZuAOqwhyNA+FJUSmXqbye42rUpSnZ8fwLjr6xenScgrgycpkPAdqF7obLW384r9SuWwAhLkdfgEWGY8hx/ulcsCp3cHp8dINMnmPMbAqlU6HeNlrfnfElJ+g5xghHqCSWFNb/IxKbz5KOJoeOxYCYtvw+FZhtoXyv6Z5P/AIHVHmVX8tN30OLzN2taCI0GRwKrk2OIHgLuvqiHjlr0pVD4Loy20HX4q/G7uNInbbolhVLlKNi5oKzFrhg+ctZUTqmt2tJXdYYRZs56UTiFYJ7Rx5s7Yn/A0cL7rp+B1xw/gvN1RFTXCyk2Nc9Q0K1x/bd5W7wRZ92N3tffM4Sxdgv5ScXOs0OgjVQ9q+wwlpbffNgHbB4+cMxsIznlOnyJYFbSm716beM2ILI2jvqggkw/PcDwYfl4XedI2nuOlTC4H2QATjCSxs8vz23q8pYqKosu0Cy2ALvoxCzdaWh/Q53JH+VuQhhHQ5/vYW3mm2QgCgxBV4LaXz5jMzDIXtJwTCFGx/wO2stRkC1/Tw678YS4/+jPSNHjqe469fVh7tAsF8HoMVSCmWRMSDx0rgNjBZWdOwDzQ4S/098ArNdh2RkZW3rqV9+D7zWUJfynQysa0OhR17nOEgXPwInFAvHSCwcV08wdTd2GAEFFZn1NsuZ8/2kTlnr/7jy6mMokErB3FDGrhutdbvq9C2IkQbjpwKbU/wXxZhIjQ6OB6LKmToXMcvroSrzrqBL03a6E6mIyJBJizxh0L3mbtLwUgnTkd4NaPAGWle6ZoCvAT8LBrWwdMSpgj0fuSbC6i6Pr2/R1PsA56Kf33rXnfmoG1ucp3qPpreTbH8qrCij4OG4SeIGCsonFyugy/E9REh4jqLBPebfnei7ZFUWdImQtp2puGGI89/CAJCkPBUbZokESJCEivWJOcGFxX++WurIRHFSc1g1eBiqwbe7kPpIJXDOjKc4AQZOLSlFnSftUAL6piByfX3LXbn/yYMigWg6Y44f+YmU3+pN5B4aJMJM+9ogL33yq+uSuehX+YlIsgK1HGH+zcWYrDp795UUtaB7wys9/+6lkudA4qZqHvGtRqXBxeIax28p+cVtk/lwhq2CvokiZlPQyaGanpD2Ly87vDZWf9zAQfXSXuqLBRejBqh29HXc+zkjuRFC85wb2EnyOrWIqrJLlQarwQ2h9U6rbhT99DqoejsSTyshNSTLz+6KmIHRfk1H5ltSostRq15GjHxtq53NCpWUwGR2latM9h59pIC2zSRKBqZEqf39wyPGcM9LcaESrVDELICAScKaTiPpY2B+wlqqHxrb+ejl6e7CxdftLUDH0m7UryKfhpGjTmqsMNo+ONZb00KTSrvh5f+/ZEfxEAt+bHh4bCgFq2bD4GshrOW4aO1Hhg8zKVe6HKkzX7g7S6hnta5FDgu7G1rMausoMts4htzkbp4ZBEwKbhSQhohzGAGEue4Ski1y/MtguW396Gp5yhpSSg/pNG3zhIYpexfmDiWXh1sGteE0eqnnWksFfO0FWkn9qfGd4EsiJ52f0HXN2lpVJhAEH4By/Qy4HSRSI2ClZ8YDdlsNoiQOLh/u6CNIDkvw52JDQLVkoy9LSkoglxzGYdnMadZ6ZwWlSMpRgcI1GBuHZiPqFDVd8Xy4dvUv2GrX6BvyW7j+rrTM8CgkiRMIUPHFjOIOuAG2jBV0AtUfc5XjApRlWbQv7gXGejbEEMpLMwRwvpEZwpBL8d8R+KGBM+z2MUr4w89ryOtkYWZVd/LaSEfX2qQn6/62O3969F+FzrLMZAUgP2o1gd8x9vr//7jtzSrYea1JYr7Z4EwmdGhy0GDToAAQgoCkkNGQcVN7+SbrrvDmJoiYeLg9Zxchru1YNbfkNYahfB9MyJjdsOMy/w3ec4pFmoT9MXGMliqdgsxcXItP3nuu2hrKbjl4fs4Y1s29E1jxusRIdhBJoPc9/ZWkt/+Hr9xab9a0Rq6+ho+R7FssrPGE9WtRBxqTJDiHqxqMpsSSgyVqcJf50VsluM+k7xS7yQF4sDLgxWNVMhyOG4YxJNnEpEUkRmBMjxU6/cRhNFcdzsdVnC4zIa0dCBFXM/OpZ+NWBuwN18fk9t5QmTp2el7+88dP6WJ/wkdKJbsbuqK3qqJzeXB6mscqESzYzH+Fm+Ks8Xnkod6p2RGeMDtkO9ZSYdMQDOyTD/G7ZZTxHm7DEAQ3XsP7P0NYJ1twyFXQdJzkzsFmQRgCuxhfmLpxMEoNTfIjovLp6v/OALrKRUU4wjtKW4l+BmhCNe60IRrimjviQByefWTVcDjhP6u2YGSc4uQQp/nqCSWV1JAjvGkoYaJ3JmGc8p1G7r+KtVvFBa3F11abLIIUQmtOKDpQC2R4VY4qojIyk6mK0KIS0GOx0EPDcXOYFM+JVzaC2By9y9ygF6Xvw83MNrP3d9xyA46dU4k0ej3fKIkPGNAGNIJ5odOYzZnuWb2QVoTx43x4OHyH8YshwSCsVirtDf+8uwBQTgMvUFPQTqubiI6RZhUwS9pW/kOkhrbASzm2FHxpvyYAgUOTHtCMdTRNqmvlAAACUoU7mdYfkwzKc2j3tCv/Bf2vP3eM/Jat795LxdW3P4qzEtyniLi0elb/FHMbfHUBHW9lljmJwaCmjqOsg0AFHtn+H1BZ9H7t5+qo2PAdWR+wmEg4L9V/U4PKp6ykCbu0huTXZI+ZQ79otMPUS6Fwv0KVxd5a8KcKs29/fjlg15d/gAJivxXAYyaf7GT45ll4WtlawYQaX+EfzuaAAA==",
 "lag-L": "data:image/webp;base64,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",
 "logo": "data:image/webp;base64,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",
 "nej": "data:image/webp;base64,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",
 "parti-F": "data:image/webp;base64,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",
 "parti-L": "data:image/webp;base64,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",
 "roll-F": "data:image/webp;base64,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",
 "roll-H": "data:image/webp;base64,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",
 "roll-L": "data:image/webp;base64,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"
};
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

/* Bilderna i src/bilder/ kommer från originalets utskriftsversion. build.js lägger in dem i sidan som IMG,
   så att alla roller laddas samtidigt och är lika stora. */
const pic = (n, alt = '') => `<img src="${IMG[n]}" alt="${alt}" class="i-${n.split('-')[0]}">`;
const PWNAME = {peek: 'Titta på korten', inv: 'Granska spelare', special: 'Extraval', kill: 'Avrättning'};
const PWSHORT = {peek: 'Titta', inv: 'Granska', special: 'Extraval', kill: 'Avrätta'};
const law = c => c === 'L' ? 'Liberal lag' : 'Fascistisk lag';
const HERO = `${pic('logo')}<div>${pic('parti-L')}${pic('parti-F')}</div>`;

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
  return `<div class="hero">${HERO}</div><div class="stack"><h1 class="hid">Secret Hitler</h1>
  <p>Bluffspelet för 5–10 spelare runt samma bord. Appen delar ut hemliga roller, räknar röster och sköter lagkorten.</p>
  ${btn('setup', 'Skapa ett spel', 'go')}
  ${framed ? '' : `<form id="joinf" class="stack"><label for="code">Har någon redan skapat spelet? Skriv in koden.</label><input id="code" class="codein" maxlength="7" autocomplete="off" autocapitalize="characters" spellcheck="false">${btn('join', 'Gå med', 'wide')}</form>`}
  <p id="note" role="status">${esc(notice)}</p>${rules()}
  <p class="small dim">Inofficiell, ideell version. <a href="https://www.secrethitler.com/">Secret Hitler</a> är skapat av Mike Boxleiter, Tommy Maranges och Mac Schubert och licensierat under <a href="https://creativecommons.org/licenses/by-nc-sa/4.0/deed.sv">CC BY-NC-SA 4.0</a>. Bilderna kommer från originalets utskriftsversion. Ändringar: bilderna är beskurna och färglagda, texterna är på svenska och reglerna sköts av en app. Den här versionen har samma licens.</p></div>`;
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
  return `<div class="role ${p.role}">${pic('roll-' + p.role)}<h2>${t[0]}</h2><p>${t[1]}</p>${p.mates.map(([j, r]) => `<p><b>${N(j)}</b> är ${r === 'H' ? 'Hitler' : 'fascist'}.</p>`).join('')}</div>`;
}
const lawBtn = (c, i) => `<button type="button" data-a="sel" data-x="${i}" aria-pressed="${sel === i}" class="law ${c} ${sel === i ? 'on' : ''}">${pic('lag-' + c)}<span>${law(c)}</span></button>`;
const lawCard = c => `<div class="law ${c}">${pic('lag-' + c)}<span>${law(c)}</span></div>`;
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
  if (k === 'vote') return wrap(`<h2>${N(g.pres)} som president och ${N(g.chan)} som kansler?</h2>${g.fas >= 3 ? `<p>Är ${N(g.chan)} Hitler vinner fascisterna direkt.</p>` : ''}<div class="vote">${[['Ja', 1], ['Nej', 0]].map(([t, v]) => `<button type="button" data-a="sel" data-x="${v}" aria-pressed="${sel === v}" class="${sel === v ? 'on' : ''}">${pic(v ? 'ja' : 'nej')}<span>${t}</span></button>`).join('')}</div>${ok('Lägg rösten', {k: 'vote', x: sel === 1})}`);
  if (k === 'pcards') return wrap(`<h2>Välj kortet du kastar</h2><p>De andra två går till ${N(g.chan)}.</p><div class="hand">${(p.hand || []).map(lawBtn).join('')}</div>${ok('Kasta kortet', {k: 'card', x: sel})}`);
  if (k === 'ccards') return wrap(`<h2>Välj kortet som blir lag</h2><div class="hand">${(p.hand || []).map(lawBtn).join('')}</div>${ok('Anta lagen', {k: 'card', x: sel})}${g.fas === 5 ? (g.vetoRefused ? `<p>${N(g.pres)} sa nej till veto. Du måste anta en lag.</p>` : btn('do', 'Föreslå veto', 'wide', JSON.stringify({i, a: {k: 'veto'}}))) : ''}`);
  if (k === 'veto') return wrap(`<h2>${N(g.chan)} vill lägga in veto</h2><p>Säger du ja kastas båda korten och räknaren för fallna regeringar går upp ett steg.</p><div class="pick">${btn('do', 'Ja, veto', '', JSON.stringify({i, a: {k: 'answer', x: true}}))}${btn('do', 'Nej, anta en lag', '', JSON.stringify({i, a: {k: 'answer', x: false}}))}</div>`);
  const r = p.result, done = btn('do', 'Klar', 'go', JSON.stringify({i, a: {k: 'done'}}));
  if (!r) return wrap('<p>Hämtar dina kort …</p>');
  if (k === 'peek') return wrap(`<h2>De tre översta korten</h2><p>Kortet till vänster ligger överst.</p><div class="hand">${r.cards.map(lawCard).join('')}</div>${done}`);
  return wrap(`<div class="role party ${r.party}">${pic('parti-' + r.party)}<h2>${N(r.who)} är ${r.party === 'L' ? 'liberal' : 'fascist'}</h2>${r.party === 'F' ? '<p>Det kan också vara Hitler.</p>' : ''}</div>${done}`);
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
  const slots = (side, k, n) => range(n).map(i => `<div class="slot ${i < k ? 'full' : ''}">${i < k ? pic('lag-' + side) : i === n - 1 ? `<span>${pic('parti-' + side)}Vinst</span>` : side === 'F' && pw[i] ? `<span>${pic('kraft-' + pw[i])}${PWSHORT[pw[i]]}</span>` : ''}</div>`).join('');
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
