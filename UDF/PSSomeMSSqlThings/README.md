# PSSomeMSSqlThings

Microsoft SQL Server helpers: instance discovery and TLS certificate renewal.

![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-blue)
![License](https://img.shields.io/badge/License-PolyForm%20Noncommercial-lightgrey)

## Functions

| Function | Description |
|---|---|
| `Get-MSSqlInstance` | Lists the instances of a computer (local or through a PSSession): version, service, TCP port, ForceEncryption and configured TLS certificate. Read only |
| `Set-MSSqlCertificate` | Prepares a new TLS certificate for an instance without restarting it: imports a non-exportable machine key into LocalMachine\My by default (use `-Exportable` to opt in), grants read access to the private key for the service account, and sets the thumbprint in the instance configuration |
| `Restart-MSSqlInstance` | Restarts the service of an instance and the dependent services that were running |
| `Get-CertificateFromSqlServer` | Reads the certificate an instance presents to its clients on the network (TLS inside TDS PRELOGIN, direct TLS for SQL Server 2022 strict mode; port of a named instance asked to the SQL Server Browser). No login, no administrator rights |

SQL Server reads its certificate when the service starts: after `Set-MSSqlCertificate`, the new certificate is used at the next restart of the instance. The encryption settings (ForceEncryption...) are never changed.

## Example

```powershell
$s = New-PSSession -ComputerName sql01
Get-MSSqlInstance -Session $s | Format-Table InstanceName, ServiceState, TcpPort, CertificateSubject, CertificateNotAfter
Set-MSSqlCertificate -Session $s -InstanceName MSSQLSERVER -PfxPath C:\certs\sql01.pfx -Password (Read-Host -AsSecureString)
Restart-MSSqlInstance -Session $s -InstanceName MSSQLSERVER   # service interruption
(Get-CertificateFromSqlServer -ComputerName sql01).Thumbprint  # certificate now presented
```

## Author

**Loïc Ade**

## License

This project is licensed under the [PolyForm Noncommercial License 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0/). See the [LICENSE](LICENSE) file for details.
