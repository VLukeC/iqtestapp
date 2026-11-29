## Jenkins stages 1–4

The repository-root `Jenkinsfile` checks out `main`, builds the app, runs the Selenium login and signup validation suite, and publishes the web and Flask API images only after the tests pass.

### Jenkins and GitHub

1. Install the Declarative Pipeline, Git, GitHub, and Credentials Binding plugins. The Linux build agent needs Node.js 22, Python 3 with `venv`, Chrome or Chromium, cURL, and Docker with Buildx. Give the Jenkins agent access to the Docker daemon. Chrome and its driver must be compatible. Selenium Manager can install a matching driver if the agent has internet access.
2. Configure a **Pipeline** job as **Pipeline script from SCM → Git**. Use the GitHub repository, branch specifier `*/main`, and script path `Jenkinsfile`. This repository’s default branch is `master`, so select `main` explicitly.
3. In Jenkins **Credentials**, add username/password credential `dockerhub` with the Docker Hub username and a write-enabled access token as the password. Add secret text credential `supabase-publishable-key` containing the hosted project’s public browser key. The pipeline defaults to the current hosted Supabase URL. Create the `iqtestapp` and `iqtestapp-api` repositories in a namespace the token can push to. Set the job’s `DOCKERHUB_NAMESPACE` parameter if that namespace differs from the login username.
4. A repository admin configures a GitHub **push** webhook pointing to `<Jenkins base URL>/github-webhook/` with content type `application/json`. The URL must be reachable from GitHub. Match any configured webhook secret on both sides.
5. Run the job once to load its Jenkinsfile and register the Jenkins trigger. Then push a new commit to `main` and confirm the build cause is a GitHub push. In the recording, show the commit SHA, Selenium logs, and both Docker Hub tags. Each image is tagged `build-<number>-<12-character-commit>`.

### Selenium tests

The Jenkins suite uses Chrome against the production React Router build. A loopback Auth fixture supplies one synthetic account for the login tests. The signup cases check form validation. The test run uses no hosted accounts, Gemini calls, or database writes. Jenkins archives Selenium and server logs under `ci-artifacts/`.

To run the Jenkins suite on Linux from the repository root:

```sh
npm ci
VITE_SUPABASE_URL=http://127.0.0.1:15421 \
VITE_SUPABASE_ANON_KEY=local-selenium-test-key \
VITE_SUPABASE_SAME_ORIGIN=false npm run build
sh selenuim_test/run-ci.sh
```

For manual tests against an app already running, install `requirements.txt` and run `ui_test.py`. Set `TEST_BASE_URL` for a different port, `TEST_HEADLESS=1` for headless Chrome, and `TEST_LOGIN_EMAIL` and `TEST_LOGIN_PASSWORD` for a dedicated test account. `quiz_tests.py` also uses these credentials and requires a running quiz backend.
