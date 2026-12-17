const { createProxyMiddleware } = require('http-proxy-middleware');

module.exports = function (app) {
  app.use(createProxyMiddleware('/api', {
    target: process.env.FINANCE_DEV_API_TARGET || 'http://127.0.0.1:8000',
    pathRewrite: { '^/api': '' },
  }));
};
