###### React Notes

# Redux Toolkit Configuration

1. Configure Store (app/store.js)

export const store = configureStore({})

2. Create Slice and add Reducers (features/nameSlice.js)

export const nameSlice = createSlice(
  {
    name: 'name',
    initialState: defineInitialState,
    reducers: {
      reducer_1: (state, action)=>{
        action.payload.property
        state.property
      },
      reducer_2: functionReference,
    }
  })

export const {reducer_1, reducer_2} = nameSlice.actions

export default nameSlice.reducer

3. Import and Register reducer in Store (which is default nameSlice.reducer)

configureStore({reducer: importedReducer})
