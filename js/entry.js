'use strict';

const wavedrom = require('wavedrom');
const onml = require('onml');

const skins = Object.assign(
  {},
  require('wavedrom/skins/default.js'),
  require('wavedrom/skins/narrow.js'),
  require('wavedrom/skins/narrower.js'),
  require('wavedrom/skins/narrowerer.js'),
  require('wavedrom/skins/lowkey.js'),
  require('wavedrom/skins/dark.js')
);

function evalSource(src) {
  try {
    return (0, eval)('(\n' + src + '\n)');
  } catch (err) {
    if (!(err instanceof SyntaxError)) {
      throw err;
    }
  }
  const mod = { exports: {} };
  const fn = new Function('module', 'exports', src);
  const ret = fn(mod, mod.exports);
  if (ret !== undefined) return ret;
  if (mod.exports && Object.keys(mod.exports).length > 0) return mod.exports;
  return (0, eval)(src);
}

globalThis.__wavedrom_add_skin = function (src) {
  const skinObj = evalSource(src);
  if (!skinObj || typeof skinObj !== 'object') {
    throw new Error('Skin file did not evaluate to an object');
  }
  Object.assign(skins, skinObj);
};

globalThis.__wavedrom_render = function (src) {
  const source = evalSource(src);
  if (!source || typeof source !== 'object') {
    throw new Error('WaveDrom input did not evaluate to an object');
  }
  const ml = wavedrom.renderAny(0, source, skins);
  return onml.s(ml);
};
