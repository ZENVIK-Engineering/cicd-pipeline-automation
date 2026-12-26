# Security

## What is protected

| Risk | Protection |
|---|---|
| Releasing a known weakness | Trivy stops the pipeline on high or critical problems that have a fix |
| A break-in through the app | The container runs as a normal user, with a read-only disk, no Linux capabilities and a memory limit |
| Changed build tools | Images have exact versions, and GitHub actions are pinned to exact commits |
| Leaked passwords | None in the code. The Jenkins password is in `.env`, which Git ignores |
| Too much access in GitHub | The workflow can only read the code. Only the publish job, on `main`, may upload an image |
| Strangers opening Jenkins | It listens on this computer only, needs a sign-in, and has sign-up turned off |

## Known limits

- **Jenkins can control all of Docker on the computer**, because it uses the Docker socket. That is fine for a local demo. On a shared server, use separate build machines instead.
- Jenkins plugins install at their newest version, so two builds of the Jenkins image can differ. Pin them for real use.
- The demo uses HTTP on your own computer. A real site needs HTTPS in front.
- Tasks are kept in memory, so they are lost at each release. A real app would use a database, and its database changes must work with both the old and new version.
- Trivy finds known problems in packages. It does not find mistakes in the app's own logic.
