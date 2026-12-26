'use strict';
(() => {
  const $ = (selector, parent = document) => parent.querySelector(selector);
  const all = (selector, parent = document) => [...parent.querySelectorAll(selector)];
  const root = document.documentElement;
  const svg = name => '<svg class="glyph" aria-hidden="true" focusable="false"><use href="assets/icons.svg?v=5#' + name + '"></use></svg>';
  let store;
  try {
    store = localStorage;
    ['keyPass', 'keyId', 'flag', 'keyName', 'ketName'].forEach(key => store.removeItem(key));
    root.dataset.theme = store.getItem('scsTheme') === 'dark' ? 'dark' : 'light';
  } catch (_) { store = null; }
  const theme = $('button[data-theme]');
  function updateThemeButton() {
    const dark = root.dataset.theme === 'dark';
    theme.innerHTML = svg(dark ? 'sun' : 'moon');
    theme.title = dark ? '切换浅色主题' : '切换深色主题';
    theme.setAttribute('aria-pressed', String(dark));
  }
  updateThemeButton();
  theme.addEventListener('click', () => {
    root.dataset.theme = root.dataset.theme === 'dark' ? 'light' : 'dark';
    updateThemeButton();
    try { store?.setItem('scsTheme', root.dataset.theme); } catch (_) {}
  });

  // Keep the original native select as the form value and the no-script fallback.
  if ($('#login')) {
    const id = $('#login-name'), role = $('#login-id'), remember = $('#remember');
    const options = all('[data-role]');
    const forget = () => {store?.removeItem('scsId'); store?.removeItem('scsRole');};
    if (store?.getItem('scsId')) {
      id.value = store.getItem('scsId'); remember.checked = true;
      role.value = store.getItem('scsRole') || '学生';
    }
    if (!store) remember.disabled = true;
    remember.addEventListener('change', () => { if (!remember.checked) forget(); });
    $('#login').addEventListener('submit', () => {
      try {
        if (remember.checked) { store.setItem('scsId', id.value.trim()); store.setItem('scsRole', role.value); }
        else forget();
      } catch (_) {}
    });
    function updateRole() {
      if (role.selectedIndex < 0) role.selectedIndex = 0;
      options.forEach(b => b.setAttribute('aria-pressed', String(b.dataset.role === role.value)));
      id.placeholder = '请输入' + ['学号','教师编号','管理员编号'][role.selectedIndex];
    }
    role.closest('label').classList.add('sr-only');
    role.tabIndex = -1;
    role.setAttribute('aria-hidden', 'true');
    options.forEach(b => b.addEventListener('click', () => {
      if (role.value !== b.dataset.role) {
        role.value = b.dataset.role;
        $('#login-password').value = '';
        updateRole();
      }
    }));
    role.addEventListener('change', updateRole);
    window.addEventListener('pageshow', updateRole);
    updateRole();
    $('.roles').hidden = false;
  }

  all('input[type=password]').forEach(input => {
    let box = input.closest('.input-box');
    if (!box) {
      box = document.createElement('span');
      box.className = 'input-box';
      input.before(box);
      box.append(input);
    }
    const toggle = document.createElement('button');
    toggle.type = 'button';
    toggle.className = 'reveal icon';
    function set(shown) {
      input.type = shown ? 'text' : 'password';
      toggle.innerHTML = svg(shown ? 'blind' : 'eye');
      toggle.setAttribute('aria-label', shown ? '隐藏密码' : '显示密码');
    }
    set(false);
    toggle.addEventListener('click', () => set(input.type === 'password'));
    input.closest('dialog')?.addEventListener('close', () => set(false));
    box.append(toggle);
  });
  all('[name=confirmPassword]').forEach(confirm => {
    const next = $('[name=newPassword]', confirm.form);
    const compare = () => {
      confirm.setCustomValidity(confirm.value && confirm.value !== next.value ? '两次输入的密码不一致。' : '');
    };
    next.addEventListener('input', compare);
    confirm.addEventListener('input', compare);
  });

  const menu = $('#sidebar'), trigger = $('#toggle'), drawer = matchMedia('(max-width: 860px)');
  if (menu) {
    const main = $('#main');
    function navigation(open = false) {
      const mobile = drawer.matches;
      document.body.classList.toggle('menu-open', mobile && open);
      main.inert = mobile && open;
      menu.inert = mobile && !open;
      const expanded = mobile ? open : !document.body.classList.contains('compact');
      trigger.setAttribute('aria-expanded', String(expanded));
      trigger.title = expanded ? '收起菜单' : '展开菜单';
      trigger.innerHTML = svg(mobile ? open ? 'close' : 'menu' : 'collapse');
      if (mobile && open) ($('a[aria-current]', menu) || $('a', menu))?.focus();
    }
    try {
      if (sessionStorage.getItem('scsNav') === 'compact') document.body.classList.add('compact');
    } catch (_) {}
    trigger.addEventListener('click', () => {
      if (drawer.matches) navigation(!document.body.classList.contains('menu-open'));
      else {
        const small = document.body.classList.toggle('compact');
        try {sessionStorage.setItem('scsNav', small ? 'compact' : 'open');} catch (_) {}
        navigation();
      }
    });
    $('.scrim').addEventListener('click', () => { navigation(); trigger.focus(); });
    drawer.addEventListener('change', () => navigation());
    navigation();
    const finder = $('#finder');
    if (finder) {
      const query = $('input', finder), matches = $('.matches', finder);
      all('nav a', menu).forEach(item => {
        const copy = item.cloneNode(true);
        copy.removeAttribute('aria-current');
        matches.append(copy);
      });
      const links = all('a', matches);
      const filter = () => {
        const key = query.value.trim().toLowerCase();
        links.forEach(a => { a.hidden = !a.textContent.toLowerCase().includes(key); });
        $('.hint', finder).hidden = Boolean($('a:not([hidden])', matches));
      };
      const open = () => {
        if ($('dialog[open]')) return;
        navigation();
        query.value = '';
        filter();
        finder.showModal();
        query.focus();
      };
      $('[data-find]').addEventListener('click', open);
      query.addEventListener('input', filter);
      finder.addEventListener('keydown', event => {
        if (event.isComposing) return;
        const choices = links.filter(a => !a.hidden);
        if (event.key === 'Enter' && event.target === query) {
          event.preventDefault(); choices[0]?.click();
        }
        if (['ArrowDown', 'ArrowUp'].includes(event.key)) {
          event.preventDefault();
          const list = [query, ...choices];
          list[(list.indexOf(event.target) + (event.key === 'ArrowDown' ? 1 : -1) + list.length) % list.length].focus();
        }
      });
      document.addEventListener('keydown', event => {
        if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'k') { event.preventDefault(); open(); }
      });
    }
    document.addEventListener('keydown', event => {
      if (event.key === 'Escape' && document.body.classList.contains('menu-open')) { navigation(); trigger.focus(); }
    });
    window.addEventListener('pageshow', () => navigation());
  }

  // Only separate sticky actions visually when the table actually overflows.
  if ('ResizeObserver' in window) {
    const resize = new ResizeObserver(entries => entries.forEach(({target}) => {
      target.classList.toggle('has-scroll', target.scrollWidth > target.clientWidth + 1);
    }));
    all('.table-wrap').forEach(wrapper => resize.observe(wrapper));
  }

  const pickAll = $('[data-pick-all]');
  if (pickAll) {
    const picks = all('input[name=pick]', pickAll.form);
    const syncPicks = () => {
      const count = picks.filter(p => p.checked).length;
      pickAll.textContent = count === picks.length ? '取消全选' : '全选';
      $('[data-picked]').textContent = '已选 ' + count + ' / ' + picks.length + ' 项';
      $('button[type=submit]', pickAll.form).disabled = count === 0;
      picks.forEach(p => p.parentElement.classList.toggle('picked', p.checked));
    };
    pickAll.hidden = false;
    pickAll.addEventListener('click', () => {
      const choose = !picks.every(p => p.checked);
      picks.forEach(p => { p.checked = choose; });
      syncPicks();
    });
    picks.forEach(p => p.addEventListener('change', syncPicks));
    window.addEventListener('pageshow', syncPicks);
    syncPicks();
  }

  const jump = $('[data-next-mark]');
  if (jump) {
    const marks = all('[name^=mark_]', jump.form);
    const empty = input => !input.readOnly && input.value === '';
    const dirty = input => input.value !== input.defaultValue;
    const count = () => {
      const filled = marks.filter(m => m.value !== '').length;
      const changed = marks.filter(dirty).length;
      $('[data-progress]').textContent = '已填 ' + filled + ' / ' + marks.length + ' 人' + (changed ? '  ·  ' + changed + ' 处未保存' : '');
      jump.hidden = !marks.some(empty);
    };
    marks.forEach(input => input.addEventListener('input', count));
    jump.addEventListener('click', () => {
      const target = marks.find(empty);
      target?.scrollIntoView({block:'center'});
      target?.focus({preventScroll:true});
    });
    window.addEventListener('pageshow', count);
    count();
  }
  document.addEventListener('click', event => {
    const button = event.target.closest('button');
    if (!button) return;
    if (button.dataset.dialog) document.getElementById(button.dataset.dialog).showModal();
    if (button.hasAttribute('data-close')) button.closest('dialog').close();
    if (button.hasAttribute('data-print')) window.print();
    if (button.hasAttribute('data-dismiss')) button.closest('.alert').remove();
  });
  document.addEventListener('submit', event => {
    const prompt = event.submitter?.dataset.confirm;
    if (prompt && !window.confirm(prompt)) {event.preventDefault();return;}
    if (event.target.method !== 'post') return;
    if (event.target.dataset.pending) {event.preventDefault();return;}
    event.target.dataset.pending = 'true';
    event.target.setAttribute('aria-busy','true');
  });
  window.addEventListener('pageshow', () => all('form[data-pending]').forEach(form => {
    delete form.dataset.pending;
    form.removeAttribute('aria-busy');
  }));
})();
