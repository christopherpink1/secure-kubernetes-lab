# Try it yourself

## Option 1: in your browser (nothing to install)

1. Click **Code**, then **Codespaces**, then **Create codespace on main**.
   Or open: https://codespaces.new/christopherpink1/secure-kubernetes-lab
   You need a free GitHub account. GitHub includes free Codespaces hours each month.
2. Wait about two minutes. A terminal opens at the bottom of the page.
3. In that terminal, type `make up` and press Enter. It takes about five minutes.
4. Type `make attack`. You should see **6 of 6 attacks stopped**.
   Runtime detection (Falco) is skipped in Codespaces because it needs direct access to a Linux kernel.
5. When you're done, close the tab. To stop using your free hours, delete the codespace at https://github.com/codespaces.

## Option 2: on your own computer

You need Docker, kind, kubectl and Helm. On Windows, use WSL.

```bash
git clone https://github.com/christopherpink1/secure-kubernetes-lab.git
cd secure-kubernetes-lab
make up       # about five minutes
make attack   # you should see 7 of 7 attacks stopped
```

## Try to break it yourself

Paste these into the same terminal, after `make up` has finished.

**1. Run an image from the internet.**

```bash
kubectl run test -n web --image=nginx
```

You'll get an error that starts with `Error from server`. The pod is never created.

**2. Read the database password as the web app.**

```bash
kubectl get secret db-credentials -n db --as=system:serviceaccount:web:web-app
```

You should see `Forbidden`. The web app's account has no access to it.

**3. Turn off a control and watch the test catch it.**

```bash
kubectl label namespace web pod-security.kubernetes.io/enforce=privileged --overwrite
make attack
```

"Run a privileged container" now shows **FAIL**, and the run ends with an error. That's the test doing its job. Put the control back:

```bash
kubectl apply -f app/namespaces.yaml
make attack
```

Everything passes again.
