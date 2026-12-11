// Shared, stroke-based interface symbols, drawn on the same 24-unit grid.
(() => {
  const paths = {
    film:'<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M7 4v16M17 4v16M3 9h4m-4 6h4m10-6h4m-4 6h4"/>',
    settings:'<path d="m9.4 4 .6-2h4l.6 2 2 .9 2.1-.5 2 3.4-1.4 1.6.2 2.4 1.2 1.8-2 3.5-2.1-.4-2 1-.6 2h-4l-.6-2-2-1-2.1.4-2-3.5 1.3-1.8.1-2.4-1.4-1.6 2-3.4 2.1.5Z" transform="translate(0 1)"/><circle cx="12" cy="12" r="3"/>',
    'arrow-right':'<path d="M4 12h15m-6-6 6 6-6 6"/>',
    'arrow-left':'<path d="M20 12H5m6 6-6-6 6-6"/>',
    'chevron-right':'<path d="m9 5 7 7-7 7"/>',
    'chevron-down':'<path d="m6 9 6 6 6-6"/>',
    laptop:'<rect x="4.7" y="4" width="14.6" height="12" rx="1.5"/><path d="M2 19h20l-2.6-3H4.6Z"/>',
    phone:'<rect x="6.4" y="2" width="11.2" height="20" rx="2.7"/><path d="M10.5 18.8h3"/>',
    file:'<path d="M6 2.7h7.6L19 8.1v12.1c0 .7-.6 1.3-1.3 1.3H6c-.8 0-1.3-.6-1.3-1.3V4c0-.8.5-1.3 1.3-1.3Z"/><path d="M13 3v5.8h5.8"/>',
    text:'<path d="M4 5.2c0-1 .7-1.7 1.7-1.7h12.6c1 0 1.7.7 1.7 1.7v10c0 1-.7 1.7-1.7 1.7h-7l-5.7 4v-4H5.7c-1 0-1.7-.7-1.7-1.7Z"/><path d="M8 8h8m-8 4h5"/>',
    check:'<path d="m4.5 12 5 5L20 6.5"/>',
    copy:'<rect x="8" y="8" width="12.5" height="13" rx="2"/><path d="M16 5V4.5A1.5 1.5 0 0 0 14.5 3h-10A1.5 1.5 0 0 0 3 4.5v10A1.5 1.5 0 0 0 4.5 16H5"/>',
    folder:'<path d="M3 7V5c0-1 .7-1.7 1.7-1.7h5L12 6h7.3c1 0 1.7.7 1.7 1.7V18c0 1-.7 1.7-1.7 1.7H4.7C3.7 19.7 3 19 3 18Z"/><path d="M3 9h18"/>',
    close:'<path d="m6 6 12 12m0-12L6 18"/>',
    wifi:'<path d="M2.2 8.5a15 15 0 0 1 19.6 0M5.7 12.5a9.5 9.5 0 0 1 12.6 0M9.3 16a4.1 4.1 0 0 1 5.4 0"/><circle cx="12" cy="19" r=".9" fill="currentColor" stroke="none"/>',
    info:'<circle cx="12" cy="12" r="9"/><path d="M12 11.3v5m0-9h.01"/>',
    alert:'<path d="m10.5 4-8 14a1.6 1.6 0 0 0 1.4 2.4h16.2a1.6 1.6 0 0 0 1.4-2.4l-8-14a1.7 1.7 0 0 0-3 0Z"/><path d="M12 9v4.2m0 3.3h.01"/>',
    download:'<path d="M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4"/>',
    upload:'<path d="M12 16V4m-5 5 5-5 5 5M4 16v4h16v-4"/>',
    globe:'<circle cx="12" cy="12" r="9"/><ellipse cx="12" cy="12" rx="4" ry="9"/><path d="M3 12h18"/>',
    image:'<rect x="3" y="3" width="18" height="18" rx="2.5"/><circle cx="8" cy="8" r="1.2"/><path d="m4 18 5-5 3 3 4.5-6 4 5"/>',
    shield:'<path d="m12 2 8 3v6.5c0 5-3.3 8.1-8 10-4.7-1.9-8-5-8-10V5Z"/><path d="m8.5 11.6 2.4 2.4 4.6-5"/>',
    edit:'<path d="m15.3 4.4 4.2 4.2-10.9 11L3 21l1.5-5.5ZM14 5.7l4.2 4.2M16 3.7l.8-.8a2.2 2.2 0 0 1 3.1 0l1.2 1.2a2.2 2.2 0 0 1 0 3.1l-.8.8"/>',
    plus:'<path d="M12 4v16M4 12h16"/>',
    link:'<path d="m10 14 4-4m-6.5 2-2 2a4.2 4.2 0 0 0 6 6l3-3a4.2 4.2 0 0 0 0-6m2-1 2-2a4.2 4.2 0 0 0-6-6l-3 3a4.2 4.2 0 0 0 0 6"/>',
    more:'<path d="M5 12h.01m7 0h.01m7 0h.01" stroke-width="3.2"/>',
    search:'<circle cx="10.5" cy="10.5" r="6.7"/><path d="m16 16 5 5"/>',
    bell:'<path d="M4.5 17c2-2.2 2.2-4.5 2.2-7a5.3 5.3 0 0 1 10.6 0c0 2.5.2 4.8 2.2 7Zm5.3 3a2.7 2.7 0 0 0 4.4 0"/>',
    clipboard:'<rect x="5" y="4.5" width="14" height="17" rx="2"/><rect x="8.5" y="2.5" width="7" height="4" rx="1.2"/>',
    save:'<path d="M4 3.5h12l4.5 4.6V20H4Z"/><path d="M7 3.5v5h9v-5M7.5 20v-7h9v7"/>',
    clock:'<circle cx="12" cy="12" r="9"/><path d="M12 6.5V12l3.5 2"/>',
  };
  Object.assign(paths, {
    tablet:'<rect x="3.8" y="2.8" width="16.4" height="18.4" rx="2.8"/><path d="M10.2 18.4h3.6"/>',
    down:paths['chevron-down'], up:'<path d="m6 15 6-6 6 6"/>', back:paths['arrow-left'],
    refresh:'<path d="M20 10a8 8 0 1 0-.5 6m.5-6v-6m0 6h-6"/>',
    'check-circle':'<circle cx="12" cy="12" r="9"/><path d="m7.5 12 3 3L17 8.8"/>',
    circle:'<circle cx="12" cy="12" r="8"/>', stop:'<rect x="5" y="5" width="14" height="14" rx="2.5"/>',
    send:'<path d="m3 10 18-7-7 18-3.5-7.5Z"/><path d="M10.5 13.5 21 3"/>',
    minus:'<path d="M5 12h14"/>', menu:'<path d="M4 6h16M4 12h16M4 18h16"/>',
    list:'<path d="M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01"/>',
    sun:'<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5"/>',
    moon:'<path d="M20.7 14a9 9 0 0 1-10.8-11 9 9 0 1 0 10.8 11Z"/>',
    activity:'<path d="M2 12h5l3-7 4 14 2.8-7H22"/>',
    paperclip:'<path d="m8.2 13.7 6-6a2.8 2.8 0 0 1 4 4l-7.6 7.6a4.8 4.8 0 0 1-6.8-6.8l8-8a3.9 3.9 0 0 1 5.7 0"/>',
  });
  window.DesignSymbols = {
    icon(name, size = 20) {
      if (name==='brand'||name==='devices') return window.DesignSymbols.mark(size);
      if (!Object.hasOwn(paths, name)) throw new Error('Unknown design symbol: ' + name);
      return '<svg aria-hidden="true" width="' + size + '" height="' + size + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linejoin="round" stroke-linecap="round">' + paths[name] + '</svg>';
    },
    mark(size = 32) {
      return '<svg aria-hidden="true" class="fs-mark" width="' + size + '" height="' + size + '" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round" stroke-linecap="round">     <path d="M6.4 8.3V5.8c0-1 .8-1.8 1.8-1.8h12c1 0 1.8.8 1.8 1.8v9c0 1-.8 1.8-1.8 1.8h-8M15.6 16.8v2.6m-2.9 0h5.8"/>     <path d="m13 7.6 2.9 2.8-2.9 2.8"/>   </g>   <path fill="currentColor" fill-rule="evenodd" d="M3.5 10h5A1.9 1.9 0 0 1 10.4 12v7.7a1.9 1.9 0 0 1-1.9 1.9h-5a1.9 1.9 0 0 1-1.9-1.9V12a1.9 1.9 0 0 1 1.9-2zm1.7 8.7a.66.66 0 0 0 0 1.3h1.6a.66.66 0 0 0 0-1.3z"/></svg>';
    }
  };
})();
