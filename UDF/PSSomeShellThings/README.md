# PSSomeShellThings

Interactive text shells over any transport, the way network equipment is driven: run a command and get its output without the echo and the prompt, wait for patterns and answer them (like expect), with automatic answers to pagers (`--More--`) and cleaning of the terminal escape sequences. The protocol modules plug their connection into it: [PSSomeSshThings](../PSSomeSshThings) (`New-SshShell`) and [PSSomeTelnetThings](../PSSomeTelnetThings) (`New-TelnetSession`), so the same script code drives SSH and Telnet equipment.

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+
- No other module (it is loaded by PSSomeSshThings and PSSomeTelnetThings)

## Installation

Import the module from the `UDF` directory:

```powershell
Import-Module "S:\Scripts\PowerShell\UDF\PSSomeShellThings"
```

## Examples

```powershell
# A shell comes from a protocol module...
$sh = New-SshShell (New-SshSession sw-core-01 -Credential $cred) -Prompt '[\w\-\.\(\)]+[>#]\s*$'
# ... or
$sh = New-TelnetSession sw-old-01 -Credential $cred -Prompt '[\w\-\.\(\)]+[>#]\s*$'

# Command output, without the echoed command and the prompt; pagers are answered
$config = Invoke-ShellCommand $sh "show running-config" -TimeoutSec 120

# Dialog: send, then wait for a pattern
Send-ShellText $sh "enable"
$null = Read-ShellText $sh -Expect '[Pp]assword:\s*$'
Send-ShellText $sh $enableSecret          # SecureString accepted
$null = Read-ShellText $sh -Expect '#\s*$'

# Several patterns, some answered automatically (like exp_continue)
Send-ShellText $sh "copy running-config startup-config"
$r = Wait-ShellPattern $sh ([ordered]@{ Confirm = '\[confirm\]|\?\s*$'; Prompt = '#\s*$' }) -Response @{ Confirm = "" }

Close-Shell $sh
```

## Functions

### Shell (7 public)

| Function | Description |
|---|---|
| `Invoke-ShellCommand` | Runs a command in a shell and returns its output, without the echoed command and the prompt |
| `Send-ShellText` | Sends text to a shell, followed by the line ending of the shell |
| `Read-ShellText` | Reads the output of a shell: until a pattern appears, or until it stays silent |
| `Wait-ShellPattern` | Waits for one of several patterns, answering some of them on the way (like expect) |
| `Close-Shell` | Closes a shell (SSH: the channel; Telnet: the connection) |
| `Test-ShellOpen` | Tells whether the transport of a shell is still open |
| `New-ShellState` | Creates a shell object over a transport (used by the protocol modules) |

### Internal functions

| Function | Description |
|---|---|
| `Update-ShellBuffer` | Reads what the transport has received, cleans it into the buffer, answers the pager |
| `Add-ShellText` | Removes escape sequences, applies backspaces and carriage returns as a terminal would |
| `Assert-Shell` | Checks that an object is a shell (and that it is open, to send) |
| `ConvertTo-ShellTerminalInput` | Converts a console key press to the bytes a terminal sends (interactive terminals) |

## Transports

A protocol module gives `New-ShellState` a transport object with `Name`, `ComputerName` and four scriptblocks:

| Member | Signature | Role |
|---|---|---|
| `Receive` | `($Transport, [int]$WaitMs)` → `byte[]` | Returns the bytes received, waiting up to WaitMs when there are none (may return none) |
| `Send` | `($Transport, [byte[]]$Data)` | Sends bytes |
| `IsOpen` | `($Transport)` → `bool` | Whether data can still come and be sent |
| `Close` | `($Transport)` | Closes the shell |

## Output cleaning

- CSI, OSC and charset escape sequences are removed; an escape sequence cut between two reads is completed with the next one.
- Backspaces are applied, a lone carriage return followed by text rewrites the current line, and the cursor moves of Windows ConPTY become line breaks.
- The pager prompts (`-PagerPattern` of the protocol cmdlets: `--More--`, `<--- More --->`, `Press any key to continue`...) are answered with `-PagerResponse` (a space) and removed from the output.

## License

This project is licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE).

## Author

Loïc Ade
