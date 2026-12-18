'use strict';

const translations = {
  en: {
    title: 'Delete your account',
    intro: 'Permanently remove your Unwrap account and personal data.',
    email: 'Email',
    password: 'Password',
    signIn: 'Sign in',
    warning: 'Your wishes, profile, photos, favorites, reservations, notifications and events you created will be removed. This cannot be undone.',
    confirm: 'I understand that deletion is permanent.',
    delete: 'Delete account',
    cancel: 'Cancel and sign out',
    choose: 'Choose a new family owner',
    empty: 'This family has no other members and will be deleted.',
    invalid: 'Incorrect email or password, or your session has expired.',
    rate: 'Too many attempts. Please wait and try again.',
    changed: 'Family membership changed. Please select new owners again.',
    error: 'Could not complete the request. Please try again.',
    success: 'Your account has been permanently deleted.',
    secure: 'Open this page over HTTPS to continue.',
  },
  cs: {
    title: 'Smazat účet',
    intro: 'Trvale odstraň svůj účet Unwrap a osobní údaje.',
    email: 'E-mail',
    password: 'Heslo',
    signIn: 'Přihlásit se',
    warning: 'Smažou se tvá přání, profil, fotografie, oblíbené, rezervace, oznámení a události, které jsi vytvořil. Tuto akci nelze vrátit.',
    confirm: 'Rozumím, že smazání je nevratné.',
    delete: 'Smazat účet',
    cancel: 'Zrušit a odhlásit se',
    choose: 'Vyber nového správce rodiny',
    empty: 'Tato rodina nemá další členy a bude smazána.',
    invalid: 'Nesprávný e-mail nebo heslo, případně vypršelo přihlášení.',
    rate: 'Příliš mnoho pokusů. Počkej a zkus to znovu.',
    changed: 'Členové rodiny se změnili. Vyber nové správce znovu.',
    error: 'Akci se nepodařilo dokončit. Zkus to znovu.',
    success: 'Tvůj účet byl trvale smazán.',
    secure: 'Pro pokračování otevři stránku přes HTTPS.',
  },
};

const login = document.getElementById('login');
const deletion = document.getElementById('delete');
const loginSection = document.getElementById('login-section');
const deleteSection = document.getElementById('delete-section');
const language = document.getElementById('language');
const familiesContainer = document.getElementById('families');
const status = document.getElementById('status');

let lang = navigator.language.startsWith('cs') ? 'cs' : 'en';
let token = null;
let userId = null;
let families = [];
let busy = false;

function translate(key) {
  return translations[lang][key];
}

function setStatus(key) {
  status.dataset.message = key || '';
  status.textContent = key ? translate(key) : '';
}

function renderLanguage() {
  document.documentElement.lang = lang;
  document.querySelectorAll('[data-text]').forEach((element) => {
    element.textContent = translate(element.dataset.text);
  });
  setStatus(status.dataset.message);
  renderFamilies();
}

function setBusy(value) {
  busy = value;
  document.querySelectorAll('button, input, select').forEach((control) => {
    control.disabled = value;
  });
}

function renderFamilies() {
  const previous = Object.fromEntries(
    Array.from(familiesContainer.querySelectorAll('select'))
      .map((select) => [select.name, select.value]),
  );
  familiesContainer.replaceChildren();
  for (const family of families.filter((item) => item.is_owner)) {
    const label = document.createElement('label');
    const name = document.createElement('span');
    name.textContent = family.name;
    label.append(name);
    const members = family.members.filter((member) => member.id !== userId);
    if (members.length === 0) {
      const note = document.createElement('span');
      note.textContent = translate('empty');
      label.append(note);
    } else {
      const select = document.createElement('select');
      select.name = family.id;
      select.required = true;
      select.append(new Option(translate('choose'), ''));
      for (const member of members) {
        select.append(new Option(member.display_name, member.id));
      }
      if (members.some((member) => member.id === previous[family.id])) {
        select.value = previous[family.id];
      }
      label.append(select);
    }
    familiesContainer.append(label);
  }
}

async function request(path, method = 'GET', body) {
  const headers = {};
  if (token) headers.Authorization = 'Bearer ' + token;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const response = await fetch('/api/v1/' + path, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
    credentials: 'omit',
    cache: 'no-store',
  });
  if (!response.ok) throw response.status;
  return response.status === 204 ? null : response.json();
}

function showError(error) {
  setStatus(error === 401 ? 'invalid' : error === 429 ? 'rate' : 'error');
}

language.value = lang;
language.addEventListener('change', () => {
  lang = language.value;
  renderLanguage();
});
renderLanguage();

if (!window.isSecureContext) {
  setBusy(true);
  setStatus('secure');
}

login.addEventListener('submit', async (event) => {
  event.preventDefault();
  if (busy) return;
  const input = new FormData(login);
  setBusy(true);
  setStatus('');
  try {
    const session = await request('auth/login', 'POST', {
      email: input.get('email'),
      password: input.get('password'),
    });
    token = session.token;
    userId = session.user.id;
    families = await request('families');
    renderFamilies();
    loginSection.hidden = true;
    deleteSection.hidden = false;
  } catch (error) {
    // If signing in succeeded but loading the families failed, revoke that
    // session before showing the sign-in form again.
    if (token) {
      try { await request('auth/logout', 'POST'); } catch (_) {}
    }
    token = null;
    userId = null;
    showError(error);
  } finally {
    login.reset();
    setBusy(false);
  }
});

deletion.addEventListener('submit', async (event) => {
  event.preventDefault();
  if (busy || !token) return;
  const input = new FormData(deletion);
  const successors = {};
  for (const select of familiesContainer.querySelectorAll('select')) {
    successors[select.name] = select.value;
  }
  setBusy(true);
  setStatus('');
  try {
    await request('auth/delete-account', 'POST', {
      password: input.get('password'),
      successors,
    });
    token = null;
    userId = null;
    families = [];
    familiesContainer.replaceChildren();
    deletion.reset();
    deleteSection.hidden = true;
    setStatus('success');
  } catch (error) {
    if (error === 409) {
      try {
        families = await request('families');
        renderFamilies();
        setStatus('changed');
      } catch (refreshError) {
        showError(refreshError);
      }
    } else {
      showError(error);
    }
  } finally {
    deletion.elements.password.value = '';
    setBusy(false);
  }
});

document.getElementById('cancel').addEventListener('click', async () => {
  if (busy) return;
  setBusy(true);
  try {
    await request('auth/logout', 'POST');
  } catch (_) {
    // The local token is discarded even if the network is unavailable.
  } finally {
    token = null;
    userId = null;
    families = [];
    familiesContainer.replaceChildren();
    deletion.reset();
    deleteSection.hidden = true;
    loginSection.hidden = false;
    setStatus('');
    setBusy(false);
  }
});
