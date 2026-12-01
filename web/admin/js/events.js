/**
 * CSP-compatible event wiring for the backoffice (audit: script-src without 'unsafe-inline').
 *
 * Markup declares handlers as data attributes instead of inline JavaScript:
 *   <button data-click="loadApprovals">            → loadApprovals()
 *   <button data-click="decideApproval"
 *           data-click-args="[&quot;id-1&quot;, true]"> → decideApproval("id-1", true)
 *
 * Supported events: click, change, input, submit, keyup, error. Arguments are a JSON array;
 * the tokens "$el", "$event", "$value", "$checked" and "$files" stand for the element, the
 * event, element.value, element.checked and element.files. Only named global functions are
 * called: nothing is evaluated, so no inline script or eval needs to be allowed.
 *
 * This file is loaded first (in <head>) so image error events are caught from the start.
 */
(function () {
  'use strict';

  var BUBBLING = ['click', 'change', 'input', 'submit', 'keyup'];

  function resolveArgs(el, ev, raw) {
    if (!raw) return [];
    var list;
    try {
      list = JSON.parse(raw);
    } catch (e) {
      console.error('[events] data-*-args bukan JSON valid:', raw);
      return null;
    }
    if (!Array.isArray(list)) return null;
    return list.map(function (v) {
      switch (v) {
        case '$el': return el;
        case '$event': return ev;
        case '$value': return el.value;
        case '$checked': return el.checked;
        case '$files': return el.files;
        default: return v;
      }
    });
  }

  function invoke(el, type, ev) {
    var name = el.getAttribute('data-' + type);
    var fn = name ? window[name] : null;
    if (typeof fn !== 'function') {
      console.error('[events] fungsi handler tidak ditemukan:', name);
      return;
    }
    var args = resolveArgs(el, ev, el.getAttribute('data-' + type + '-args'));
    if (args === null) return;
    try {
      var result = fn.apply(el, args);
      if (result && typeof result.catch === 'function') {
        result.catch(function (err) { console.error('[events] ' + name + ':', err); });
      }
    } catch (err) {
      console.error('[events] ' + name + ':', err);
    }
  }

  BUBBLING.forEach(function (type) {
    var selector = '[data-' + type + ']';
    document.addEventListener(type, function (ev) {
      var node = ev.target instanceof Element ? ev.target : null;
      // Same order as inline handlers: innermost element first, then its ancestors, until a
      // handler stops propagation.
      var el = node ? node.closest(selector) : null;
      while (el) {
        if (type === 'click' && el.tagName === 'A' && el.getAttribute('href') === '#') {
          ev.preventDefault();
        }
        invoke(el, type, ev);
        if (ev.cancelBubble) break;
        el = el.parentElement ? el.parentElement.closest(selector) : null;
      }
    });
  });

  // error does not bubble: listen in the capture phase.
  document.addEventListener('error', function (ev) {
    var el = ev.target;
    if (el && el.nodeType === 1 && el.hasAttribute('data-error')) invoke(el, 'error', ev);
  }, true);

  // ---- small named helpers replacing former inline statements -------------------------

  window.dmbHideAndReveal = function (el, revealId) {
    el.classList.add('hidden');
    var other = document.getElementById(revealId);
    if (other) other.classList.remove('hidden');
  };

  window.dmbAddHidden = function (el) { el.classList.add('hidden'); };

  window.dmbHideSelf = function (el) { el.style.display = 'none'; };

  window.dmbCallOnEnter = function (ev, fnName) {
    if (!ev || ev.key !== 'Enter') return;
    var fn = window[fnName];
    if (typeof fn === 'function') fn.apply(null, Array.prototype.slice.call(arguments, 2));
  };

  window.dmbClickById = function (id) {
    var el = document.getElementById(id);
    if (el) el.click();
  };

  window.dmbPreventThen = function (ev, fnName) {
    if (ev) ev.preventDefault();
    var fn = window[fnName];
    if (typeof fn === 'function') fn();
  };

  window.dmbToggleHiddenUnless = function (id, value, expected) {
    var el = document.getElementById(id);
    if (el) el.classList.toggle('hidden', value !== expected);
  };

  window.dmbSetTextById = function (id, value) {
    var el = document.getElementById(id);
    if (el) el.innerText = value;
  };

  window.dmbSetImageSrcById = function (id, value) {
    var el = document.getElementById(id);
    if (el) el.src = value;
  };

  window.dmbSetContentFlag = function (key, checked) {
    window.setContentValue(key, checked ? 'true' : 'false');
  };

  window.dmbClearContentValue = function (key) {
    window.setContentValue(key, '');
    window.renderContentPage();
  };

  window.dmbApplyAssetFromSelect = function (url, el) {
    if (!el.value) return;
    window.applyAssetToSlot(url, el.value);
    el.value = '';
  };

  function setPath(root, path, value) {
    var obj = root;
    for (var i = 0; i < path.length - 1; i++) {
      if (obj == null) return;
      obj = obj[path[i]];
    }
    if (obj != null) obj[path[path.length - 1]] = value;
  }

  // termsVisualData is a top-level `let` in legal_terms.js: reachable by name from this
  // script (shared global lexical scope), not as window.termsVisualData.
  window.dmbSetTermsValue = function (value) {
    // eslint-disable-next-line no-undef
    setPath(termsVisualData, Array.prototype.slice.call(arguments, 1), value);
  };

  window.dmbSetTermsLines = function (value) {
    // eslint-disable-next-line no-undef
    setPath(termsVisualData, Array.prototype.slice.call(arguments, 1), String(value).split('\n'));
  };
})();
