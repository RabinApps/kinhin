use std::{io::{BufRead, BufReader}, os::unix::process::CommandExt, process::{Command, Stdio}};
extern "C" { fn killpg(p: i32, s: i32) -> i32; fn kill(p: i32, s: i32) -> i32; }
fn main() {
    let mut c = Command::new("/bin/sh").args(["-c", "sleep 30 & echo $!; wait"]).stdout(Stdio::piped()).process_group(0).spawn().unwrap();
    let mut l = String::new(); BufReader::new(c.stdout.take().unwrap()).read_line(&mut l).unwrap();
    unsafe { killpg(c.id() as i32, 9) }; c.wait().unwrap(); std::thread::sleep(std::time::Duration::from_millis(300));
    println!("rust process_group + killpg: grandchild survives: {}", unsafe { kill(l.trim().parse().unwrap(), 0) } == 0);
}
