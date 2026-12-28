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
