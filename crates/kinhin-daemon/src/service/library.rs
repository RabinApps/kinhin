//! The `library_*` methods. `job_start` saves an image in the library and uses one.

use super::Service;
use crate::call::LibraryCall;
use crate::{Answer, Refusal};

impl Service {
    pub(super) async fn library(&self, asked: LibraryCall) -> Result<Answer, Refusal> {
        let workshop = &self.workshop;
        match asked {
            LibraryCall::Overview { workspace } => Answer::with(&workshop.library(workspace.as_deref()).await?),
            LibraryCall::SignIn => Answer::with(&self.sign_ins.start(workshop, &self.stop).await?),
            LibraryCall::SignInStatus => Answer::with(&self.sign_ins.status()),
            LibraryCall::CancelSignIn => {
                self.sign_ins.cancel();
                Ok(Answer::empty())
            }
            LibraryCall::SignOut => {
                self.sign_ins.cancel();
                Answer::with(&workshop.sign_out_of_library().await?)
            }
            LibraryCall::Image(asked) => Answer::with(&workshop.library_image(asked).await?),
            LibraryCall::Delete(asked) => {
                workshop.delete_from_library(asked).await?;
                Ok(Answer::empty())
            }
            LibraryCall::PlanSave { source, guest } => Answer::with(&workshop.plan_library_save(source, guest).await?),
            LibraryCall::PlanUse(asked) => Answer::with(&workshop.plan_library_use(&asked).await?.on_the_wire()),
        }
    }
}
