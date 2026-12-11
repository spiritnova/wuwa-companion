// Finishes signing in to WuWa Companion. The app opened sign-in with a random "pair" id; Supabase sent the browser
// back here with a one-time code. We hand that code to the app through the database (put_login_code); the app picks
// it up and swaps it for a session with a secret only it has, so the code alone can't sign anyone in.
(function () {
  var SB = "https://dgdgwxmttlajyrsvmjsb.supabase.co";
  var KEY = "sb_publishable_GETE3qWi5joNsnw0bJUaBg_Pm82fJhe"; // public by design: the database rules decide what it can do
  var q = new URLSearchParams(location.search), h = new URLSearchParams(location.hash.slice(1));
  var pair = q.get("pair") || "", code = q.get("code") || "";
  var err = q.get("error_description") || h.get("error_description") || q.get("error") || h.get("error");
  // keep the code out of the address bar and history
  try { history.replaceState(null, "", location.pathname); } catch (e) { }

  function show(state, title, msg) {
    var card = document.getElementById("card");
    card.setAttribute("data-state", state);
    document.getElementById("title").textContent = title;
    document.getElementById("msg").textContent = msg;
  }
  function done() {
    show("ok", "You're signed in", "Go back to WuWa Companion: it finishes on its own in a few seconds. You can close this tab.");
    setTimeout(function () { try { window.close(); } catch (e) { } }, 2500);
  }

  if (err) {
    show("err", "Sign-in didn't finish", err.replace(/\+/g, " ") + ". Go back to WuWa Companion and try again.");
    return;
  }
  if (!/^[0-9a-f]{32,64}$/i.test(pair) || !code) {
    show("err", "Nothing to finish here", "This page finishes signing in to WuWa Companion. Start from Sign in inside the app.");
    return;
  }
  var tries = 0;
  (function send() {
    fetch(SB + "/rest/v1/rpc/put_login_code", {
      method: "POST",
      headers: { "apikey": KEY, "Content-Type": "application/json" },
      body: JSON.stringify({ p_pair: pair, p_code: code })
    }).then(function (r) {
      if (r.ok) return done();
      throw new Error("status " + r.status);
    }).catch(function () {
      if (++tries < 3) return setTimeout(send, 1500);
      show("err", "Couldn't reach the server", "Check your internet connection, then go back to WuWa Companion and sign in again.");
    });
  })();
})();
