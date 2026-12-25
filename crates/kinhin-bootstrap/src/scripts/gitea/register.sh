"{{agent}}/gitea-runner" register --no-interactive {{ephemeral}}\
    --instance {{url}} \
    --token-file .kinhin-token \
    --labels {{labels}} \
    --name {{name}}
