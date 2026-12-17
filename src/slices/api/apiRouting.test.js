import { categoriesApi } from './categoriesApi';
import { operationsApi } from './operationsApi';
import { usersApi } from './usersApi';

jest.mock('@reduxjs/toolkit/query/react', () => ({
  createApi: (options) => options,
  fetchBaseQuery: ({ baseUrl }) => baseUrl,
}));

test('finance API slices send requests to the same-origin proxy', () => {
  expect(categoriesApi.baseQuery).toBe('/api/category');
  expect(operationsApi.baseQuery).toBe('/api/operation');
  expect(usersApi.baseQuery).toBe('/api/user');
});
