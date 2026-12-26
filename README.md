# CI/CD pipeline automation

A small web app with a complete path from code change to live: test, build, security scan, release without downtime, and rollback. It runs in **Jenkins** and in **GitHub Actions**.

![Pipeline](docs/pipeline.png)

**Status:** a portfolio project. The Jenkins pipeline releases to Docker on one computer. The GitHub workflow releases to a temporary machine to prove the release works, then publishes the image. Nothing runs in a paid cloud.

## The flow

| Step | What happens | If it fails |
|---|---|---|
| 1. Start | Jenkins looks for a new commit every minute. GitHub Actions starts on every push to `main` and every pull request | |
| 2. Test | Nine checks on the app run inside the image build | The pipeline stops |
| 3. Build | The image is named after the commit, so you always know what is running | The pipeline stops |
| 4. Scan | Trivy looks for known security problems | Stops on high or critical problems that have a fix |
| 5. Deploy | The new version starts beside the live one and must pass its health check | It is removed; visitors never see it |
| 6. Switch | The proxy moves visitors to the new version and checks what they receive | The proxy goes back to the old version |
| 7. Rollback | The version before stays running, so going back takes seconds | Nothing changes |

Every step is a command in [`pipeline.sh`](pipeline.sh). Jenkins, GitHub Actions and your own computer all run the same script, so a failure can be repeated anywhere.

## Try it for free

You need Docker, Git and Bash (Git Bash on Windows).

```bash
./pipeline.sh test
./pipeline.sh build
./pipeline.sh scan
./pipeline.sh deploy      # then open http://localhost:8088/version
./pipeline.sh rollback    # needs two releases first
./pipeline.sh clean       # removes the demo containers
```

`./tests/test_deploy.sh` proves the release with real containers. It keeps sending requests while it releases a good version, tries a broken one and rolls back. It fails if a single request fails.

## Run it in Jenkins

1. Copy `.env.example` to `.env` and set a password.
2. Start Jenkins: `docker compose up -d --build`
3. Open <http://localhost:8085> and sign in as `admin`.
4. Commit a change to `main`. The `cicd-demo` job starts within about a minute.
5. To go back, choose **Build with Parameters**, then `rollback`.
6. Stop Jenkins: `docker compose down` (add `-v` to delete its data too).

Jenkins is set up entirely from [`jenkins/casc.yaml`](jenkins/casc.yaml), so there is nothing to click.

Security choices and known limits are in [SECURITY.md](SECURITY.md).
