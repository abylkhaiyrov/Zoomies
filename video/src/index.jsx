import { Composition, registerRoot } from "remotion";
import { Demo } from "./Demo.jsx";

const Root = () => <Composition id="Demo" component={Demo} width={1280} height={720} fps={30} durationInFrames={600} />;

registerRoot(Root);
