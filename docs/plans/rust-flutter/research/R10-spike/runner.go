package main
import ("bufio";"fmt";"net";"os";"os/exec";"sort";"strconv";"strings";"time")
var bins = []string{"dart", "dartiso", "rust"}
var metrics []string
var res = map[string]map[string][]float64{}
func add(k, m string, v float64) { if res[k] == nil { res[k] = map[string][]float64{} }; if _, ok := res[k][m]; !ok && k == "dart" { metrics = append(metrics, m) }; res[k][m] = append(res[k][m], v) }
func med(v []float64) float64 { s := append([]float64{}, v...); sort.Float64s(s); return s[len(s)/2] }
func ping(p string) bool { c, err := net.DialTimeout("unix", p, time.Second); if err != nil { return false }; defer c.Close(); c.SetDeadline(time.Now().Add(2 * time.Second)); fmt.Fprint(c, "{\"id\":1,\"method\":\"ping\"}\n"); l, _ := bufio.NewReader(c).ReadString('\n'); return strings.Contains(l, "\"ok\":true") }
func start(dir, k, n string) (*exec.Cmd, string, float64) {
	p := "/tmp/kb-" + k + n + ".sock"; os.Remove(p)
	c := exec.Command(dir+"/"+k, p); c.Env = append(os.Environ(), "FIXTURE="+dir+"/fixture.json"); c.Stderr = os.Stderr
	t := time.Now(); if err := c.Start(); err != nil { panic(err) }
	for !ping(p) { if time.Since(t) > 10*time.Second { panic(k + " no start") }; time.Sleep(500 * time.Microsecond) }
	return c, p, float64(time.Since(t).Microseconds()) / 1000
}
func stop(c *exec.Cmd) { c.Process.Kill(); c.Wait() }
func rss(pid int) float64 { b, _ := os.ReadFile(fmt.Sprintf("/proc/%d/status", pid)); for _, l := range strings.Split(string(b), "\n") { if strings.HasPrefix(l, "VmRSS:") { v, _ := strconv.ParseFloat(strings.Fields(l)[1], 64); return v / 1024 } }; return 0 }
func load(dir string, a ...string) []float64 { c := exec.Command(dir+"/load", a...); o, err := c.Output(); if err != nil { fmt.Println("load err", a, err) }; var r []float64; for _, f := range strings.Fields(string(o)) { v, _ := strconv.ParseFloat(f, 64); r = append(r, v) }; for len(r) < 4 { r = append(r, 0) }; return r }
func main() {
	dir := os.Args[1]
	for round := 0; round < 5; round++ {
		order := append([]string{}, bins...); if round%2 == 1 { order[0], order[2] = order[2], order[0] }
		for _, k := range order {
			var colds []float64
			for i := 0; i < 10; i++ { c, _, ms := start(dir, k, strconv.Itoa(i)); colds = append(colds, ms); stop(c) }
			add(k, "cold start ms", med(colds))
			c, p, _ := start(dir, k, "x"); time.Sleep(500 * time.Millisecond); add(k, "idle RSS MB", rss(c.Process.Pid))
			for _, t := range [][3]string{{"ping c8", "ping", "8"}, {"status20 c8", "status", "8"}, {"status500 c8", "status500", "8"}, {"spawn+parse c8", "spawn", "8"}, {"heavy c4", "heavy", "4"}} {
				r := load(dir, p, t[1], t[2], "3"); add(k, t[0]+" req/s", r[0]); add(k, t[0]+" p99 ms", r[2]); add(k, t[0]+" fails", r[3])
			}
			r := load(dir, p, "ping", "4", "4", "heavy"); add(k, "ping while heavy p99 ms", r[2])
			time.Sleep(3 * time.Second); add(k, "RSS MB after load", rss(c.Process.Pid)); stop(c)
		}
		fmt.Println("round", round, "done")
	}
	fmt.Printf("%-30s %10s %10s %10s\n", "metric", "dart", "dartiso", "rust")
	for _, m := range metrics { fmt.Printf("%-30s %10.2f %10.2f %10.2f\n", m, med(res["dart"][m]), med(res["dartiso"][m]), med(res["rust"][m])) }
}
