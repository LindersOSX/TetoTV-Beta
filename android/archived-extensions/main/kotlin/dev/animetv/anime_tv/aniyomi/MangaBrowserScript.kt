package dev.animetv.anime_tv.aniyomi

import org.json.JSONObject

/** Fixed host-owned extraction logic; extension APK bytecode never reaches the browser. */
internal object MangaBrowserScript {
    fun forChapter(path: String): String = """
        (() => {
          'use strict';
          const target = ${JSONObject.quote(path)};
          const bridge = window.TetoMangaRecipe;
          // A blank iframe can otherwise recover unwrapped fetch/XHR from a
          // fresh realm. Frames are not needed by this app-owned chapter recipe.
          for (const method of ['createElement', 'createElementNS']) {
            const create = Document.prototype[method];
            Document.prototype[method] = function(...args) {
              const element = create.apply(this, args);
              if (element.tagName && element.tagName.toUpperCase() === 'IFRAME') {
                Object.defineProperty(element, 'contentWindow', {get: () => null, configurable: false});
              }
              return element;
            };
          }
          const parse = JSON.parse.bind(JSON), stringify = JSON.stringify.bind(JSON);
          let complete = false;
          let navigationRequested = false;
          bridge.progress(1);
          window.addEventListener('error', () => bridge.scriptError());
          window.addEventListener('unhandledrejection', () => bridge.scriptError());
          function capture(value) {
            const pages = value && (value.chapterPages || (value.data && value.data.chapterPages));
            // SPA loaders fetch before committing history. Checking pathname
            // here would discard the correct chapter response before navigation.
            if (!complete && navigationRequested && pages && Array.isArray(pages.edges)) {
              complete = true; bridge.pages(stringify({chapterPages: pages}));
            }
            return value;
          }
          JSON.parse = (...args) => capture(parse(...args));
          const responseJson = Response.prototype.json;
          Response.prototype.json = function() { return responseJson.call(this).then(capture); };
          function network(url, options = {}) {
            const raw = bridge.request(stringify({url: new URL(url, location.href).href,
              method: options.method || 'GET', body: options.body || '',
              headers: Object.fromEntries(new Headers(options.headers || {}).entries())}));
            const result = parse(raw);
            if (result.error) throw new Error('Manga source request failed');
            const binary = atob(result.bodyBase64 || '');
            const bytes = Uint8Array.from(binary, c => c.charCodeAt(0));
            return new Response(bytes, {status: result.statusCode, headers: result.headers});
          }
          window.fetch = (input, options = {}) => Promise.resolve().then(async () => {
            if (input instanceof Request) {
              const request = input.clone();
              options = {method: request.method, headers: request.headers,
                body: request.method === 'GET' ? '' : await request.text(), ...options};
              input = request.url;
            }
            return network(input, options);
          });
          // Public site clients may use fetch or XHR. Both use the same broker;
          // neither can fall back to Chromium sockets (connect-src remains none).
          class BrokerXHR extends EventTarget {
            constructor() {
              super(); this.readyState = 0; this.status = 0; this.statusText = '';
              this.response = null; this.responseText = ''; this.responseType = '';
              this.timeout = 0; this.withCredentials = false; this.upload = new EventTarget();
              this._headers = new Headers(); this._aborted = false;
            }
            _event(name) {
              const event = new Event(name); this.dispatchEvent(event);
              if (typeof this['on' + name] === 'function') this['on' + name](event);
            }
            _state(value) { this.readyState = value; this._event('readystatechange'); }
            open(method, url, async = true, user = null, password = null) {
              if (!async || user || password) throw new Error('Unsupported browser request');
              this._method = String(method).toUpperCase(); this._url = new URL(url, location.href).href;
              this._headers = new Headers(); this._aborted = false; this._state(1);
            }
            setRequestHeader(name, value) { this._headers.append(name, value); }
            getResponseHeader(name) { return this._responseHeaders ? this._responseHeaders.get(name) : null; }
            getAllResponseHeaders() {
              return this._responseHeaders ? [...this._responseHeaders].map(([k,v]) => k + ': ' + v).join('\r\n') : '';
            }
            overrideMimeType() {}
            abort() { this._aborted = true; this.status = 0; this._state(4); this._event('abort'); this._event('loadend'); }
            send(body = null) {
              if (this.readyState !== 1) throw new Error('Request not opened');
              this._event('loadstart');
              Promise.resolve().then(async () => {
                const response = network(this._url, {method:this._method, headers:this._headers, body:body || ''});
                if (this._aborted) return;
                this.status = response.status; this.statusText = response.statusText;
                this.responseURL = this._url; this._responseHeaders = response.headers; this._state(2);
                const bytes = await response.arrayBuffer();
                if (this._aborted) return;
                this._state(3);
                if (this.responseType === 'arraybuffer') this.response = bytes;
                else if (this.responseType === 'blob') this.response = new Blob([bytes], {type:this.getResponseHeader('content-type') || ''});
                else {
                  this.responseText = new TextDecoder().decode(bytes);
                  this.response = this.responseType === 'json' ? JSON.parse(this.responseText) : this.responseText;
                }
                this._state(4); this._event('load'); this._event('loadend');
              }).catch(() => {
                if (this._aborted) return;
                this.status = 0; this._state(4); this._event('error'); this._event('loadend');
              });
            }
          }
          for (const [name, value] of Object.entries({UNSENT:0,OPENED:1,HEADERS_RECEIVED:2,LOADING:3,DONE:4})) {
            BrokerXHR[name] = value; BrokerXHR.prototype[name] = value;
          }
          window.XMLHttpRequest = BrokerXHR;
          window.WebSocket = window.EventSource = class { constructor() { throw new Error('Unsupported browser transport'); } };
          navigator.sendBeacon = () => false;
          let readinessChecks = 0;
          const timer = setInterval(() => {
            if (complete) { clearInterval(timer); return; }
            if (document.title.includes('Just a moment') || document.querySelector('.captcha-overlay--visible,#challenge-running')) {
              clearInterval(timer); bridge.verificationRequired(); return;
            }
            readinessChecks++;
            if (location.pathname !== target && document.body &&
                (document.querySelector('[data-href]') || readinessChecks >= 12)) {
              navigationRequested = true;
              bridge.progress(2);
              const anchor = document.createElement('a');
              anchor.href = target; anchor.setAttribute('data-href', target);
              document.body.appendChild(anchor); anchor.click();
            }
            if (location.pathname === target) bridge.progress(3);
          }, 750);
        })();
    """.trimIndent()
}
