package main
import ("bufio";"fmt";"net";"os";"sort";"strconv";"sync";"sync/atomic";"time")
func call(p, m string) bool {
	c, err := net.Dial("unix", p); if err != nil { return false }
	defer c.Close(); c.SetDeadline(time.Now().Add(30*time.Second))
	fmt.Fprintf(c, "{\"id\":1,\"method\":\"%s\"}\n", m)
	line, err := bufio.NewReaderSize(c, 1<<20).ReadString('\n')
	return err == nil && len(line) > 10
}
func main() {
	p, m := os.Args[1], os.Args[2]; conc, _ := strconv.Atoi(os.Args[3]); secs, _ := strconv.Atoi(os.Args[4])
	var mu sync.Mutex; var lat []float64; var fail int64; var wg sync.WaitGroup
	if len(os.Args) > 5 { go func() { for { call(p, os.Args[5]) } }() }
	end := time.Now().Add(time.Duration(secs) * time.Second)
	for i := 0; i < conc; i++ { wg.Add(1); go func() { defer wg.Done()
		for time.Now().Before(end) { t := time.Now(); if !call(p, m) { atomic.AddInt64(&fail, 1); time.Sleep(time.Millisecond); continue }
			d := float64(time.Since(t).Microseconds()) / 1000; mu.Lock(); lat = append(lat, d); mu.Unlock() } }() }
	wg.Wait(); sort.Float64s(lat); n := len(lat); if n == 0 { fmt.Println("0 0 0", fail); return }
	fmt.Printf("%.0f %.3f %.3f %d\n", float64(n)/float64(secs), lat[n/2], lat[n*99/100], fail)
}
