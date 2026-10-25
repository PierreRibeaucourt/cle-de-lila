# List the certificates of the Secure Boot databases (db, KEK, dbDefault) as subjects. Read-only; run elevated.
param([string]$Out)
$x509 = [Guid]'a5c059a1-94e4-4aa7-87b5-ab155c2bf072'
$lines = @("SecureBoot: $(try { Confirm-SecureBootUEFI } catch { $_.Exception.Message })")
foreach ($name in 'db', 'KEK', 'dbDefault') {
    try { $b = (Get-SecureBootUEFI -Name $name).Bytes } catch { $lines += "${name}: $($_.Exception.Message)"; continue }
    $lines += "${name}: $($b.Length) bytes"
    $o = 0
    while ($o + 28 -le $b.Length) {
        $type = [Guid]::new([byte[]]$b[$o..($o + 15)])
        $listSize = [BitConverter]::ToUInt32($b, $o + 16)
        $headerSize = [BitConverter]::ToUInt32($b, $o + 20)
        $sigSize = [BitConverter]::ToUInt32($b, $o + 24)
        $e = $o + 28 + $headerSize
        while ($e + $sigSize -le $o + $listSize) {
            if ($type -eq $x509) {
                $der = [byte[]]$b[($e + 16)..($e + $sigSize - 1)]
                $c = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($der)
                $lines += "   $($c.Subject)"
            } else { $lines += "   (hash $type)" }
            $e += $sigSize
        }
        $o += $listSize
    }
}
$lines | Set-Content -Encoding utf8 $Out
