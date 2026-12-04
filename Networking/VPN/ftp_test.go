package main

import (
	"bufio"
	"crypto/tls"
	"encoding/pem"
	"fmt"
	"io"
	"net"
	"net/http/httptest"
	"net/netip"
	"os"
	"os/exec"
	"path"
	"strconv"
	"strings"
	"testing"
)

// Keep the control socket open while the client opens each passive socket.
// The private hostname only resolves through the fixture's tunnel DNS.
func TestFTP(t *testing.T) {
	client := os.Getenv("FARCAST_FTP_CLIENT")
	if client == "" {
		t.Skip("run scripts/test-ftp.sh")
	}
	cert := httptest.NewTLSServer(nil)
	defer cert.Close()
	ca := path.Join(t.TempDir(), "ca.pem")
	if err := os.WriteFile(ca, pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: cert.Certificate().Raw}), 0600); err != nil {
		t.Fatal(err)
	}
	for _, mode := range []string{"direct", "vpn", "explicit", "implicit", "untrusted"} {
		t.Run(mode, func(t *testing.T) {
			encrypted := mode != "direct" && mode != "vpn"
			host := "127.0.0.1"
			listen := func(port int) (net.Listener, error) { return net.Listen("tcp4", "127.0.0.1:0") }
			port := 21
			if mode == "implicit" {
				port = 990
			}
			cmd := exec.Command(client)
			cmd.Env = os.Environ()
			if mode != "direct" {
				r, server := fixture(t)
				dns, err := server.ListenUDPAddrPort(netip.MustParseAddrPort("10.111.0.1:53"))
				if err != nil {
					t.Fatal(err)
				}
				syntheticDNS(t, dns)
				host = "example.com"
				r.Host = host
				r.Configuration.DNS = "10.111.0.1"
				r.Port = port
				r.FTP = true
				listen = func(p int) (net.Listener, error) {
					return server.ListenTCPAddrPort(netip.AddrPortFrom(netip.MustParseAddr("10.111.0.1"), uint16(p)))
				}
				lease, _, _, _ := helper(t, r)
				cmd.Env = append(cmd.Env, fmt.Sprintf("FTP_LEASE=%d", lease), "FTP_TOKEN="+r.Token)
			}
			listener, err := listen(port)
			if err != nil {
				t.Fatal(err)
			}
			defer listener.Close()
			cmd.Env = append(cmd.Env, "FTP_HOST="+host, fmt.Sprintf("FTP_PORT=%d", listener.Addr().(*net.TCPAddr).Port))
			if encrypted {
				cmd.Env = append(cmd.Env, "FTP_TLS=yes")
			}
			if mode == "untrusted" {
				cmd.Env = append(cmd.Env, "FTP_REJECT=yes")
			} else {
				cmd.Env = append(cmd.Env, "FTP_TEST_CA="+ca)
			}
			go func() {
				c, err := listener.Accept()
				if err != nil {
					return
				}
				defer c.Close()
				if mode == "implicit" {
					c = tls.Server(c, cert.TLS)
				}
				fmt.Fprint(c, "220 ready\r\n")
				reader := bufio.NewReader(c)
				var passive net.Listener
				files := map[string][]byte{}
				folders := map[string]bool{"/": true}
				cwd := "/"
				var from string
				protected := false
				for {
					line, err := reader.ReadString('\n')
					if err != nil {
						return
					}
					verb, arg, _ := strings.Cut(strings.TrimRight(line, "\r\n"), " ")
					target := arg
					if !path.IsAbs(target) {
						target = path.Join(cwd, target)
					}
					reply := "200 ok"
					switch verb {
					case "AUTH":
						fmt.Fprint(c, "234 proceed\r\n")
						c = tls.Server(c, cert.TLS)
						reader = bufio.NewReader(c)
						continue
					case "PROT":
						protected = arg == "P"
					case "USER":
						reply = "331 password"
					case "PASS":
						reply = "230 ready"
					case "PWD":
						reply = "257 \"/\""
					case "CWD":
						if !folders[target] {
							reply = "550 missing"
							break
						}
						cwd = target
						reply = "250 changed"
					case "MKD":
						folders[target] = true
						reply = "257 created"
					case "RMD":
						delete(folders, target)
						reply = "250 removed"
					case "EPSV":
						passive, err = listen(0)
						if err != nil {
							return
						}
						reply = fmt.Sprintf("229 (|||%d|)", passive.Addr().(*net.TCPAddr).Port)
					case "SIZE":
						reply = "213 " + strconv.Itoa(len(files[target]))
					case "RNFR":
						from = target
						reply = "350 proceed"
					case "RNTO":
						if _, ok := files[from]; !ok {
							reply = "550 missing"
							break
						}
						files[target] = files[from]
						delete(files, from)
						reply = "250 renamed"
					case "DELE":
						delete(files, target)
						reply = "250 removed"
					case "MLSD", "LIST", "STOR", "RETR":
						if encrypted && !protected {
							return
						}
						if mode == "direct" && verb == "MLSD" {
							passive.Close()
							fmt.Fprint(c, "502 unsupported\r\n")
							continue
						}
						fmt.Fprint(c, "150 opening\r\n")
						stream, err := passive.Accept()
						passive.Close()
						if err != nil {
							return
						}
						if protected {
							stream = tls.Server(stream, cert.TLS)
							if stream.(*tls.Conn).Handshake() != nil {
								return
							}
						}
						switch verb {
						case "STOR":
							files[target], _ = io.ReadAll(stream)
						case "RETR":
							stream.Write(files[target])
						default:
							entry := func(item, kind string, size int) {
								if item == "/" || path.Dir(item) != cwd {
									return
								}
								if verb == "MLSD" {
									fmt.Fprintf(stream, "type=%s;size=%d; %s\r\n", kind, size, path.Base(item))
									return
								}
								mode := "-"
								if kind == "dir" {
									mode = "d"
								}
								fmt.Fprintf(stream, "%srw------- 1 user group %d Jan 01 10:30 %s\r\n", mode, size, path.Base(item))
							}
							for item, data := range files {
								entry(item, "file", len(data))
							}
							for item := range folders {
								entry(item, "dir", 0)
							}
						}
						stream.Close()
						reply = "226 complete"
					case "QUIT":
						return
					}
					fmt.Fprint(c, reply+"\r\n")
				}
			}()
			if output, err := cmd.CombinedOutput(); err != nil {
				t.Fatalf("client failed: %v %.500s", err, output)
			}
		})
	}
}
