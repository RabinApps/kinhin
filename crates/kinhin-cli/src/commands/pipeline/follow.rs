//! What of a log that grows is new. `PipelineCommand.LogFollower`.

/// How many characters at the end of the last text find the place to go on from.
const ANCHOR: usize = 200;

/// Remembers the end of what was printed. A log only keeps its newest part, so its length says nothing.
#[derive(Default)]
pub(super) struct Follower(String);

impl Follower {
    pub(super) fn is_empty(&self) -> bool {
        self.0.is_empty()
    }

    /// What came after the last text, or all of `text` when nothing of that is in it.
    pub(super) fn news(&mut self, text: &str) -> String {
        let end = text.char_indices().rev().nth(ANCHOR - 1).map_or(0, |(at, _)| at);
        let end = text.get(end..).unwrap_or_default().to_owned();
        let last = std::mem::replace(&mut self.0, end);
        if last.is_empty() {
            return text.to_owned();
        }
        text.rsplit_once(&last).map_or_else(
            || format!("\n… output restarted …\n{text}"),
            |(_, news)| news.to_owned(),
        )
    }
}
